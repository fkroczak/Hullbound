class_name Codex
extends RefCounted
## Lexikon: welche Schiffe und Spezies der Spieler schon gesehen hat (user://codex.json, über alle
## Runs hinweg). Schiffe gelten als entdeckt, sobald man gegen sie kämpft, Spezies, sobald jemand
## dieser Spezies in der eigenen Crew ist. Das eigene Schiff und die Menschen kennt man von Anfang an.
## Story-Fragmente (data/story.json) schalten Prolog, Sektoren, Bosse und das Finale frei.

const PATH := "user://codex.json"
const SHIPS_DIR := "res://data/ships"
const KIND_SHIP := "ships"
const KIND_SPECIES := "species"
const KIND_STORY := "story"
const STORY_PATH := "res://data/story.json"
## Spielmechaniken (Entern, Teleporter …), Texte in data/codex_tech.json.
const KIND_TECH := "tech"
const TECH_PATH := "res://data/codex_tech.json"
## Schon gesehene Zwischensequenzen (data/cutscenes.json, Cutscenes).
const KIND_CUTSCENE := "cutscenes"
const STARTERS := {KIND_SHIP: ["mensch_frachter", "korvette", "schlepper"], KIND_SPECIES: ["mensch"]}

static var _known: Dictionary = {}
static var _ships: Dictionary = {}  # id -> JSON-Daten
static var _story: Array = []  # Fragmente aus data/story.json
static var _tech: Dictionary = {}  # id -> {name, icon, hint, text}


static func _load() -> void:
	if not _known.is_empty():
		return
	_known = {KIND_SHIP: {}, KIND_SPECIES: {}, KIND_STORY: {}, KIND_TECH: {}, KIND_CUTSCENE: {}}
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary:
			for kind: String in _known:
				if parsed.get(kind) is Dictionary:
					_known[kind] = parsed[kind]
	for kind: String in STARTERS:
		for id: String in STARTERS[kind]:
			_known[kind][id] = true


static func is_known(kind: String, id: String) -> bool:
	_load()
	return _known.get(kind, {}).has(id)


## Vermerkt einen Eintrag. Liefert true, wenn er neu ist.
static func discover(kind: String, id: String) -> bool:
	_load()
	if id == "" or is_known(kind, id):
		return false
	_known[kind][id] = true
	save()
	return true


static func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_known))


## Alle Schiffe aus data/ships, die eigenen zuerst (Frachter vorn), dann nach Hülle.
static func ship_ids() -> Array[String]:
	if _ships.is_empty():
		for file in DirAccess.get_files_at(SHIPS_DIR):
			if file.ends_with(".json"):
				var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHIPS_DIR.path_join(file)))
				if data is Dictionary:
					_ships[file.get_basename()] = data
	var ids: Array[String] = []
	ids.assign(_ships.keys())
	ids.sort_custom(func(a: String, b: String) -> bool:
		var sa: bool = a in STARTERS[KIND_SHIP]
		var sb: bool = b in STARTERS[KIND_SHIP]
		if sa != sb:
			return sa
		if sa:  # eigene Schiffe in der Reihenfolge von STARTERS (Frachter zuerst)
			return STARTERS[KIND_SHIP].find(a) < STARTERS[KIND_SHIP].find(b)
		return int(_ships[a].get("hull", 0)) < int(_ships[b].get("hull", 0)) or (int(_ships[a].get("hull", 0)) == int(_ships[b].get("hull", 0)) and a < b))
	return ids


static func ship(id: String) -> Dictionary:
	if _ships.is_empty():
		ship_ids()
	return _ships.get(id, {})


static func species_ids() -> Array[String]:
	var ids := Species.ids()
	ids.erase(Species.DEFAULT)
	ids.push_front(Species.DEFAULT)
	return ids


static func _load_story() -> void:
	if not _story.is_empty():
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(STORY_PATH))
	if data is Dictionary:
		_story = data.get("fragments", [])


static func story_ids() -> Array[String]:
	_load_story()
	var ids: Array[String] = []
	for f: Dictionary in _story:
		ids.append(str(f.get("id", "")))
	return ids


static func story(id: String) -> Dictionary:
	_load_story()
	for f: Dictionary in _story:
		if f.get("id", "") == id:
			return f
	return {}


## Fragmente, die beim Erreichen von `sector` (Jagd) freigeschaltet werden.
static func story_for_sector(sector: int) -> Array[String]:
	_load_story()
	var ids: Array[String] = []
	for f: Dictionary in _story:
		if f.has("sector") and int(f.sector) <= sector:
			ids.append(str(f.id))
	return ids


## Zum Testen: Bekanntes vergessen und neu laden (liest user://codex.json beim nächsten Zugriff).
static func reload() -> void:
	_known = {}


static func tech_ids() -> Array[String]:
	if _tech.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(TECH_PATH))
		if data is Dictionary:
			for id: String in data:
				if not id.begins_with("_"):
					_tech[id] = data[id]
	var ids: Array[String] = []
	ids.assign(_tech.keys())
	return ids


static func tech(id: String) -> Dictionary:
	if _tech.is_empty():
		tech_ids()
	return _tech.get(id, {})


static func count_known() -> Vector2i:
	var known := 0
	var total := 0
	for id in tech_ids():
		total += 1
		known += 1 if is_known(KIND_TECH, id) else 0
	for id in ship_ids():
		total += 1
		known += 1 if is_known(KIND_SHIP, id) else 0
	for id in species_ids():
		total += 1
		known += 1 if is_known(KIND_SPECIES, id) else 0
	for id in story_ids():
		total += 1
		known += 1 if is_known(KIND_STORY, id) else 0
	return Vector2i(known, total)
