class_name RunLog
extends RefCounted
## Run-Protokoll für das Balancing: je Station (Start, jeder Sprung) ein Eintrag mit Ziel, Ereignissen,
## Kämpfen und den Änderungen an Hülle, Treibstoff, Rohstoffen und Crew. Am Run-Ende kommen Ergebnis,
## Ursache und Spielzeit dazu, und das Protokoll landet als JSON in user://runlogs/ (die letzten
## KEEP Dateien bleiben). Läuft mit dem Spielstand mit (SaveGame Version 8). Selbst sendet es nichts;
## mit Zustimmung teilt der Autoload RunUpload die Dateien anonym (RunShare).

const DIR := "user://runlogs"
const KEEP := 20

## Für Tests umlenkbar.
static var dir := DIR

var started := ""
var mode := ""
var seed_value := 0
var loadout: Dictionary = {}
## Gespielte Sekunden (nur laufendes Spiel, ohne Pausen und Dialoge).
var play_time := 0.0
var entries: Array[Dictionary] = []
var result := ""
var cause := ""
var ended := ""
## Datei, in die das Protokoll geschrieben wurde ("" = noch nicht).
var file := ""
## Lief der Run schon vor dem Protokoll (alter Spielstand)? Dann fehlen frühe Stationen.
var partial := false
var _open := false
var _start: Dictionary = {}


static func snapshot(run: RunState) -> Dictionary:
	var names: Array[String] = []
	for m: CrewMember in run.ship.crew:
		names.append(m.display_name)
	return {"hull": run.ship.hull, "fuel": run.fuel, "scrap": run.scrap, "crew": names}


static func for_run(run: RunState) -> RunLog:
	var rl := RunLog.new()
	rl.started = Time.get_datetime_string_from_system()
	rl.mode = run.mode
	rl.seed_value = run.seed_value
	rl.loadout = run.loadout.duplicate(true)
	rl.begin(run, "start")
	return rl


## Neue Station: schließt die vorige (Änderungen seit ihrem Beginn) und öffnet die nächste.
func begin(run: RunState, kind: String, node_id := -1) -> void:
	close(run)
	var type := ""
	if node_id >= 0 and node_id < run.map.nodes.size():
		type = str(run.map.nodes[node_id].type)
	entries.append({"step": entries.size(), "kind": kind, "sector": run.sector, "jump": run.total_jumps,
		"node": node_id, "type": type, "events": [], "battles": []})
	_start = snapshot(run)
	_open = true
	run.ship.death_causes.clear()


## Zusatzinfo zur offenen Station (z. B. "events" -> Ereignis-ID, "battles" -> Gegner und Ausgang).
func note(key: String, value: Variant) -> void:
	if entries.is_empty():
		return
	var e: Dictionary = entries.back()
	if e.get(key) is Array:
		(e[key] as Array).append(value)
	else:
		e[key] = value


func close(run: RunState) -> void:
	if not _open or entries.is_empty():
		return
	_open = false
	var now := snapshot(run)
	var e: Dictionary = entries.back()
	e["hull"] = int(now.hull) - int(_start.hull)
	e["fuel"] = int(now.fuel) - int(_start.fuel)
	e["scrap"] = int(now.scrap) - int(_start.scrap)
	e["crew_lost"] = (_start.crew as Array).filter(func(n: String) -> bool: return not (now.crew as Array).has(n))
	var causes := {}
	for n: String in e.crew_lost:
		if run.ship.death_causes.has(n):
			causes[n] = run.ship.death_causes[n]
	if not causes.is_empty():
		e["crew_causes"] = causes
	run.ship.death_causes.clear()
	e["crew_gained"] = (now.crew as Array).filter(func(n: String) -> bool: return not (_start.crew as Array).has(n))


## Run vorbei: letzte Station schließen, Ergebnis und Ursache festhalten.
func finish(run: RunState, p_cause: String) -> void:
	if ended != "":
		return
	close(run)
	result = run.result
	cause = p_cause
	ended = Time.get_datetime_string_from_system()


## Bezeichnung einer Station für die Auswertung, z. B. "Kampf: Plünderer" oder "Ereignis: wrack_1".
static func label(e: Dictionary) -> String:
	var battles: Array = e.get("battles", [])
	if not battles.is_empty():
		return Loc.t("Kampf: %s") % Loc.t(str(battles.back().get("enemy", "?")))
	var events: Array = e.get("events", [])
	if not events.is_empty():
		return Loc.t("Ereignis: %s") % str(events[0])
	match str(e.get("type", "")):
		"haendler":
			return Loc.t("Händler")
		"reparatur":
			return Loc.t("Reparaturstation")
	return Loc.t("Sprung %d") % int(e.get("jump", 0)) if e.get("kind") != "start" else Loc.t("Start")


## Lesbare Todesursache (Schlüssel aus ShipState.death_causes).
static func cause_text(cause: String) -> String:
	match cause:
		"entern":
			return Loc.t("Enterer")
		"treffer":
			return Loc.t("Treffer")
		"feuer":
			return Loc.t("Feuer")
		"sauerstoff":
			return Loc.t("Sauerstoff")
		"drueben":
			return Loc.t("auf dem Gegnerschiff")
		"aussenteam":
			return Loc.t("Außeneinsatz")
	return Loc.t("Ereignis")


## Die größten Verluste: Stationen mit der meisten verlorenen Hülle und alle Crew-Verluste
## (höchstens `count` Zeilen).
func biggest_losses(count := 3) -> Array[String]:
	var lines: Array[String] = []
	for e: Dictionary in entries:
		var causes: Dictionary = e.get("crew_causes", {})
		for name: String in e.get("crew_lost", []):
			var where := label(e)
			if causes.has(name):
				where = cause_text(str(causes[name])) + ", " + where
			lines.append(Loc.t("%s gestorben (%s)") % [name, where])
	var hull_hits := entries.filter(func(e: Dictionary) -> bool: return int(e.get("hull", 0)) < 0)
	hull_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.hull) < int(b.hull))
	for e: Dictionary in hull_hits:
		lines.append(Loc.t("Hülle %d (%s)") % [int(e.hull), label(e)])
	return lines.slice(0, count)


func to_dict() -> Dictionary:
	return {"started": started, "ended": ended, "mode": mode, "seed": seed_value, "loadout": loadout,
		"play_time": snappedf(play_time, 0.1), "result": result, "cause": cause, "partial": partial,
		"open": _open, "start": _start, "entries": entries}


static func from_dict(d: Dictionary) -> RunLog:
	var rl := RunLog.new()
	rl.started = str(d.get("started", ""))
	rl.ended = str(d.get("ended", ""))
	rl.mode = str(d.get("mode", ""))
	rl.seed_value = int(d.get("seed", 0))
	rl.loadout = d.get("loadout", {}) if d.get("loadout") is Dictionary else {}
	rl.play_time = float(d.get("play_time", 0.0))
	rl.result = str(d.get("result", ""))
	rl.cause = str(d.get("cause", ""))
	rl.partial = bool(d.get("partial", false))
	rl._open = bool(d.get("open", false))
	rl._start = d.get("start", {}) if d.get("start") is Dictionary else {}
	if not rl._start.has("crew"):
		rl._open = false
	for e: Variant in d.get("entries", []):
		if e is Dictionary:
			rl.entries.append(e)
	return rl


## Schreibt das Protokoll nach user://runlogs/run-<Zeit>.json und löscht ältere über KEEP hinaus.
## Gibt den Dateipfad zurück ("" = Schreiben gescheitert).
func write() -> String:
	if file != "":
		return file
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := (ended if ended != "" else Time.get_datetime_string_from_system()).replace(":", "-")
	var target := dir.path_join("run-%s.json" % stamp)
	var n := 2
	while FileAccess.file_exists(target):
		target = dir.path_join("run-%s-%d.json" % [stamp, n])
		n += 1
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	file = target
	prune()
	return file


## Alle Protokolle in `dir`, älteste zuerst (der Zeitstempel im Namen sortiert).
static func files() -> Array[String]:
	var names := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool:
		return n.begins_with("run-") and n.ends_with(".json"))
	names.sort()
	var out: Array[String] = []
	for n: String in names:
		out.append(dir.path_join(n))
	return out


## Neuestes Protokoll in `dir` ("" = keins).
static func latest_file() -> String:
	var all := files()
	return all.back() if not all.is_empty() else ""


## Alle Protokolle als ein kompaktes JSON-Bündel {"runlogs": [...]}, je Eintrag mit "file" (Dateiname).
## tools/runlog_report.py liest das Bündel direkt. "" = keins lesbar.
static func export_all_text() -> String:
	var logs: Array = []
	for path: String in files():
		var text := export_text(path)
		if text == "":
			continue
		var data: Dictionary = JSON.parse_string(text)
		data["file"] = path.get_file()
		logs.append(data)
	return JSON.stringify({"runlogs": logs}) if not logs.is_empty() else ""


## Wie copy_to_clipboard, aber alle Protokolle. Gibt die Anzahl zurück (0 = nichts kopiert).
static func copy_all_to_clipboard() -> int:
	var text := export_all_text()
	if text == "":
		return 0
	DisplayServer.clipboard_set(text)
	return (JSON.parse_string(text).runlogs as Array).size()


## Protokoll als kompaktes JSON (eine Zeile) zum Weitergeben, "" = nicht lesbar.
static func export_text(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return JSON.stringify(data) if data is Dictionary else ""


## Legt das Protokoll in die Zwischenablage (am Handy der einfachste Weg nach draußen:
## user:// liegt im privaten App-Speicher). Gibt zurück, ob es geklappt hat.
static func copy_to_clipboard(path: String) -> bool:
	var text := export_text(path) if path != "" else ""
	if text == "":
		return false
	DisplayServer.clipboard_set(text)
	return true


static func prune() -> void:
	var names := Array(DirAccess.get_files_at(dir)).filter(func(n: String) -> bool:
		return n.begins_with("run-") and n.ends_with(".json"))
	names.sort()  # Zeitstempel im Namen: älteste zuerst
	while names.size() > KEEP:
		DirAccess.remove_absolute(dir.path_join(names.pop_front()))
