class_name EventBook
extends RefCounted
## Ereignisse aus data/events.json und data/planet_events.json (Format siehe "_doc" dort).
## Reine Logik, keine Nodes.

const PATH := "res://data/events.json"
## Planeten-Ereignisketten (Pool „planet“ für den Anfang, „planet_stufe“ für Folgestufen).
const PLANET_PATH := "res://data/planet_events.json"

var events: Dictionary = {}  # id -> Ereignis


static func load_default() -> EventBook:
	var book := EventBook.new()
	for path in [PATH, PLANET_PATH]:
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(data) != TYPE_DICTIONARY:
			push_error("Ereignisse sind kein gültiges JSON: %s" % path)
			continue
		for e: Dictionary in data.get("events", []):
			book.events[e.id] = e
	return book


func get_event(id: String) -> Dictionary:
	return events.get(id, {})


func ids_in_pool(pool: String) -> Array[String]:
	var result: Array[String] = []
	for id: String in events:
		if events[id].get("pool", "") == pool:
			result.append(id)
	return result


## Gewichtet ein Ereignis aus dem Pool ziehen; `exclude` (schon verwendet) nur, solange noch andere übrig sind.
func pick(pool: String, rng: RandomNumberGenerator, exclude := {}) -> String:
	var ids := ids_in_pool(pool)
	var fresh := ids.filter(func(id: String) -> bool: return not exclude.has(id))
	if not fresh.is_empty():
		ids = fresh
	if ids.is_empty():
		return ""
	var total := 0.0
	for id in ids:
		total += float(events[id].get("weight", 1.0))
	var roll := rng.randf() * total
	for id in ids:
		roll -= float(events[id].get("weight", 1.0))
		if roll <= 0.0:
			return id
	return ids.back()


## Prüft alle Ereignisse auf Tippfehler in Effekten und Bedingungen. Liefert Fehlertexte.
func validate() -> Array[String]:
	const EFFECTS := ["scrap", "fuel", "hull", "hull_full", "crew_hp", "crew_lose", "crew_add", "species", "flag", "weapon", "quest", "battery", "module", "land", "story", "ending", "upgrade", "perk", "peace", "name"]
	var errors: Array[String] = []
	for id: String in events:
		var e: Dictionary = events[id]
		for key in ["title", "text", "choices"]:
			if not e.has(key):
				errors.append("%s: %s fehlt" % [id, key])
		errors.append_array(_check_talk(id, e.get("talk", [])))
		var ship_id := str(e.get("ship", ""))
		if ship_id != "" and ship_id != RunState.ENEMY_SHIP and not FileAccess.file_exists(RunState.SHIPS_DIR % ship_id):
			errors.append("%s: unbekanntes Schiff %s" % [id, ship_id])
		if e.get("pool", "") == "verhandlung" and ship_id != RunState.ENEMY_SHIP:
			errors.append("%s: Verhandlung zeigt nicht den Gegner (ship: %s)" % [id, RunState.ENEMY_SHIP])
		for key: String in e.get("fail", {}):
			if not EFFECTS.has(key) or key == "quest":
				errors.append("%s: unbekannter Effekt %s in fail" % [id, key])
		for choice: Dictionary in e.get("choices", []):
			if choice.get("outcomes", []).is_empty():
				errors.append("%s: Option ohne Ausgang" % id)
			for outcome: Dictionary in choice.get("outcomes", []):
				for effects: Dictionary in [outcome.get("effects", {}), outcome.get("victory", {})]:
					for key: String in effects:
						if not EFFECTS.has(key):
							errors.append("%s: unbekannter Effekt %s" % [id, key])
					if effects.has("quest") and events.get(effects.quest, {}).get("pool", "") != "auftrag":
						errors.append("%s: Auftrag %s fehlt oder liegt nicht im Pool auftrag" % [id, effects.quest])
					if effects.has("weapon") and not Weapon.known(str(effects.weapon)):
						errors.append("%s: unbekannte Waffe %s" % [id, effects.weapon])
					if effects.has("perk") and Upgrades.perk(str(effects.perk)).is_empty():
						errors.append("%s: unbekannter Perk %s" % [id, effects.perk])
					if effects.has("upgrade") and Upgrades.system_rule(str(effects.upgrade)).is_empty():
						errors.append("%s: unbekanntes System %s in upgrade" % [id, effects.upgrade])
					if effects.has("species") and not Species.known(str(effects.species)):
						errors.append("%s: unbekannte Spezies %s" % [id, effects.species])
				errors.append_array(_check_talk(id, outcome.get("talk", [])))
				if outcome.has("next") and not events.has(outcome.next):
					errors.append("%s: Folgeereignis %s fehlt" % [id, outcome.next])
				var walk: Dictionary = outcome.get("walk", {})
				for key in ["next", "fail"]:
					if walk.has(key) and not events.has(walk[key]):
						errors.append("%s: Folgeereignis %s der Planetenkarte fehlt" % [id, walk[key]])
				if not walk.is_empty() and not walk.has("next"):
					errors.append("%s: Planetenkarte ohne next" % id)
				for effects: Dictionary in [outcome.get("effects", {}), outcome.get("victory", {})]:
					for story in RunState.story_ids(effects):
						if Codex.story(story).is_empty():
							errors.append("%s: unbekanntes Story-Fragment %s" % [id, story])
			var req: Dictionary = choice.get("requires", {})
			for story: Variant in req.get("story", []):
				if Codex.story(str(story)).is_empty():
					errors.append("%s: unbekanntes Story-Fragment %s in requires" % [id, story])
			if req.has("species") and not Species.known(str(req.species)):
				errors.append("%s: unbekannte Spezies %s in requires" % [id, req.species])
	return errors


## Story-Fragmente, die ein Ereignis in irgendeinem Ausgang freischalten kann (effects und victory).
func story_reveals(id: String) -> Array[String]:
	var result: Array[String] = []
	for choice: Dictionary in get_event(id).get("choices", []):
		for outcome: Dictionary in choice.get("outcomes", []):
			for effects: Dictionary in [outcome.get("effects", {}), outcome.get("victory", {})]:
				for sid in RunState.story_ids(effects):
					if not result.has(sid):
						result.append(sid)
	return result


## Gespräch: Liste von [Sprecher, Zeile], beide nicht leer.
static func _check_talk(id: String, talk: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(talk) != TYPE_ARRAY:
		errors.append("%s: talk ist keine Liste" % id)
		return errors
	for entry: Variant in talk:
		if typeof(entry) != TYPE_ARRAY or (entry as Array).size() != 2 or str(entry[0]) == "" or str(entry[1]) == "":
			errors.append("%s: Gesprächszeile muss [Sprecher, Zeile] sein" % id)
	return errors
