class_name RunShare
extends RefCounted
## Anonymes Teilen der Run-Protokolle fürs Balancing (nur mit Zustimmung, Einstellung `share_logs`).
## Ziel ist ein Google Formular mit einem Absatzfeld; jede Antwort landet als Zeile in der
## verknüpften Google Tabelle. Kein eigener Server, keine Anmeldung, kein Schlüssel im Spiel.
## Gesendet wird das Protokoll wie in user://runlogs/ (keine Namen des Spielers, keine Geräte-ID)
## plus Spielversion und Plattform. Lange Protokolle (über PLAIN_LIMIT Zeichen; eine Tabellenzelle
## fasst 50 000) gehen gzip-komprimiert als "gz1:" + Base64. tools/runlog_report.py liest beides.
## Reine Logik; das Senden übernimmt der Autoload RunUpload (scripts/run_upload.gd).

const FORM_URL := "https://docs.google.com/forms/d/e/1FAIpQLSepDm4rhSvf_urSvmE6c8hXhwCdkXshtkjia80ve75HAZcTvw/formResponse"
const FIELD := "entry.1705780857"
const PLAIN_LIMIT := 40000
const GZ_PREFIX := "gz1:"
## Merkliste der schon gesendeten (oder bewusst übersprungenen) Protokolle, Dateinamen.
const SENT_FILE := "shared.json"

## Einstellung `share_logs`: noch nicht gefragt, ja, nein.
const ASK := "ask"
const YES := "ja"
const NO := "nein"


## Im Browser geht das Teilen nicht: Google erlaubt fremden Seiten keinen Zugriff auf die Antwort
## (kein CORS). Jedes Senden sähe wie ein Fehler aus und käme bei jedem Start erneut.
static func available() -> bool:
	return not OS.has_feature("web")


static func enabled() -> bool:
	return available() and str(Settings.get_value("share_logs")) == YES


## Schon entschieden? Wo Teilen nicht geht, gibt es auch nichts zu fragen.
static func asked() -> bool:
	return not available() or str(Settings.get_value("share_logs")) != ASK


## Protokoll (JSON-Text) mit Version und Plattform als Text fürs Formularfeld ("" = nicht lesbar).
static func payload(log_text: String, version: String, platform: String) -> String:
	var data: Variant = JSON.parse_string(log_text)
	if not (data is Dictionary):
		return ""
	data["client"] = {"version": version, "platform": platform}
	return encode(JSON.stringify(data))


## Kurz: JSON wie es ist (in der Tabelle lesbar). Lang: gzip + Base64 mit Präfix.
static func encode(text: String) -> String:
	if text.length() <= PLAIN_LIMIT:
		return text
	return GZ_PREFIX + Marshalls.raw_to_base64(text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))


static func decode(value: String) -> String:
	if not value.begins_with(GZ_PREFIX):
		return value
	var raw := Marshalls.base64_to_raw(value.substr(GZ_PREFIX.length()))
	return raw.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()


## Rumpf der POST-Anfrage (application/x-www-form-urlencoded).
static func body(value: String) -> String:
	return FIELD + "=" + value.uri_encode()


## Gesendete Dateinamen (Merkliste in RunLog.dir).
static func sent() -> Array[String]:
	var out: Array[String] = []
	var path := RunLog.dir.path_join(SENT_FILE)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if parsed is Array:
		for n: Variant in parsed:
			out.append(str(n))
	return out


## Merkliste schreiben; Namen, deren Datei nicht mehr existiert (RunLog.prune), fallen weg.
static func save_sent(names: Array[String]) -> void:
	var keep: Array[String] = []
	for n in names:
		if FileAccess.file_exists(RunLog.dir.path_join(n)) and not keep.has(n):
			keep.append(n)
	DirAccess.make_dir_recursive_absolute(RunLog.dir)
	var f := FileAccess.open(RunLog.dir.path_join(SENT_FILE), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(keep))


## Protokolle, die noch zu senden sind (Pfade, älteste zuerst).
static func pending() -> Array[String]:
	var done := sent()
	var out: Array[String] = []
	for path: String in RunLog.files():
		if not done.has(path.get_file()):
			out.append(path)
	return out


## Als gesendet merken.
static func mark_sent(path: String) -> void:
	var names := sent()
	names.append(path.get_file())
	save_sent(names)


## Zustimmung festhalten. Bei Ja gelten alle vorhandenen Protokolle außer `include` (Dateipfad,
## z. B. der gerade beendete Run) als erledigt: Geteilt wird erst ab der Zustimmung.
static func set_consent(yes: bool, include := "") -> void:
	Settings.set_value("share_logs", YES if yes else NO)
	if not yes:
		return
	var names := sent()
	for path: String in RunLog.files():
		if path != include and not names.has(path.get_file()):
			names.append(path.get_file())
	save_sent(names)
