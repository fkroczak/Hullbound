class_name Cutscenes
extends RefCounted
## Zwischensequenzen aus data/cutscenes.json (Format siehe "_doc" dort). Reine Daten, keine Nodes.
## Gesehene Sequenzen merkt das Lexikon (Codex, Art KIND_CUTSCENE), über alle Runs hinweg.

const PATH := "res://data/cutscenes.json"
## Szenen, die CutscenePlayer zeichnen kann (art eines Bilds).
const ARTS := ["planet_abflug", "kristall", "jaeger", "sprung", "echos", "faltung", "funk", "station", "tor",
	"wrack", "flaggschiff_fall", "saal", "gefalteter"]

static var _list: Array = []


static func _load() -> void:
	if not _list.is_empty():
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		_list = data.get("cutscenes", [])


static func ids() -> Array[String]:
	_load()
	var out: Array[String] = []
	for c: Dictionary in _list:
		out.append(str(c.id))
	return out


static func get_scene(id: String) -> Dictionary:
	_load()
	for c: Dictionary in _list:
		if c.id == id:
			return c
	return {}


static func exists(id: String) -> bool:
	return not get_scene(id).is_empty()


## Läuft von selbst: gibt es sie, und wurde sie noch nie gezeigt?
static func is_new(id: String) -> bool:
	return exists(id) and not Codex.is_known(Codex.KIND_CUTSCENE, id)


static func mark_seen(id: String) -> void:
	Codex.discover(Codex.KIND_CUTSCENE, id)


## Gesehene Sequenz, die zu einem Story-Fragment gehört (Lexikon: erneut ansehen), sonst "".
static func for_story(story_id: String) -> String:
	_load()
	for c: Dictionary in _list:
		if str(c.get("story", "")) == story_id and Codex.is_known(Codex.KIND_CUTSCENE, str(c.id)):
			return str(c.id)
	return ""


## Prüft das Format: Szenen bekannt, Zeilen [Sprecher, Text], Fragmente vorhanden. Liefert Fehlertexte.
static func validate(arts: Array = ARTS) -> Array[String]:
	_load()
	var errors: Array[String] = []
	for c: Dictionary in _list:
		var id := str(c.get("id", "?"))
		if str(c.get("title", "")) == "":
			errors.append("%s: title fehlt" % id)
		var story := str(c.get("story", ""))
		if story != "" and Codex.story(story).is_empty():
			errors.append("%s: unbekanntes Fragment %s" % [id, story])
		var shots: Array = c.get("shots", [])
		if shots.is_empty():
			errors.append("%s: keine Bilder" % id)
		for shot: Dictionary in shots:
			if not arts.has(str(shot.get("art", ""))):
				errors.append("%s: unbekannte Szene %s" % [id, shot.get("art", "")])
			var ship := str((shot.get("params", {}) as Dictionary).get("ship", ""))
			if ship != "" and not ResourceLoader.exists("res://assets/ships/%s_aussen.png" % ship):
				errors.append("%s: Schiff %s ohne Außenhülle" % [id, ship])
			var lines: Array = shot.get("lines", [])
			if lines.is_empty():
				errors.append("%s: Bild ohne Text" % id)
			for line: Variant in lines:
				if typeof(line) != TYPE_ARRAY or (line as Array).size() != 2 or str(line[1]) == "":
					errors.append("%s: Zeile muss [Sprecher, Text] sein" % id)
	return errors
