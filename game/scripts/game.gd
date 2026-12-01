extends Node
## Autoload „Game“: hält den laufenden Run über Szenenwechsel hinweg, wechselt zwischen
## Hauptmenü und Schiff, speichert den Run (je Modus ein Slot, siehe SaveGame) und die Bestwerte.

const TITLE_SCENE := "res://scenes/title.tscn"
const SHIP_SCENE := "res://scenes/ship.tscn"
const HIGHSCORE_PATH := Loadout.HIGHSCORE_PATH

var run: RunState
## Modus, den das Hauptmenü zuletzt gestartet oder fortgesetzt hat.
var mode := RunState.MODE_HUNT
## Darf gerade gespeichert werden? Im Kampf und während eines Sprungs nicht (der Stand davor gilt).
var can_save := true
## Der laufende Run ist das Tutorial: wird nie gespeichert und zählt nicht für Bestwerte.
var tutorial := false

## Feste Karte fürs Tutorial; alle Nachbarn des Startsystems werden zu Kämpfen.
const TUTORIAL_SEED := 20261124


func _ready() -> void:
	Settings.apply()


## Liefert den laufenden Run: erst aus dem Spielstand des Modus, sonst neu.
func ensure_run() -> RunState:
	if run == null:
		run = SaveGame.load_run(mode)
		if run == null:
			new_run(mode)
	return run


## Neuer Run mit der Startausrüstung `loadout` (siehe Loadout; leer = Standardstart).
func new_run(p_mode := mode, seed_value := 0, loadout := {}) -> RunState:
	mode = p_mode
	tutorial = false
	SaveGame.clear(mode)
	run = RunState.new(seed_value, mode, loadout)
	save()
	return run


## Setzt den gespeicherten Run eines Modus fort (oder beginnt einen neuen, falls keiner da ist).
func continue_run(p_mode: String) -> RunState:
	mode = p_mode
	tutorial = false
	run = null
	return ensure_run()


## Tutorial: ein Jagd-Run auf fester Karte, der keinen Spielstand berührt. Der erste Sprung
## führt sicher in einen Kampf gegen einen einfachen Piratenkutter.
func start_tutorial() -> RunState:
	tutorial = true
	run = RunState.new(TUTORIAL_SEED, RunState.MODE_HUNT)
	for id: int in run.node().links:
		run.map.node(id).type = "kampf"
		run.node_events.erase(id)
	return run


## Tutorial verlassen: zurück ins Hauptmenü, nichts wird gespeichert.
func end_tutorial() -> void:
	tutorial = false
	run = null
	to_title()


## Speichert den Run; ein beendeter Run wird gelöscht. Der erreichte Sektor zählt schon während
## des Runs als Bestwert (damit schaltet er neue Schiffe frei, siehe Loadout).
func save() -> void:
	if run == null or tutorial:
		return
	record_score(run)
	if run.result != "":
		SaveGame.clear(run.mode)
	else:
		SaveGame.save(run)


## Bester erreichter Sektor je Modus (Endlos: Punktzahl, Jagd: wie weit man kam); mit
## `difficulty_id` der eigene Rekord dieses Schwierigkeitsgrads (nur Stufen mit own_record).
func best_score(p_mode: String, difficulty_id := "") -> int:
	if difficulty_id != "":
		p_mode = record_key(p_mode, difficulty_id)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HIGHSCORE_PATH)) if FileAccess.file_exists(HIGHSCORE_PATH) else null
	return int((data as Dictionary).get(p_mode, 0)) if data is Dictionary else 0


func record_score(r: RunState) -> void:
	var data: Dictionary = {}
	if FileAccess.file_exists(HIGHSCORE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HIGHSCORE_PATH))
		if parsed is Dictionary:
			data = parsed
	var score := r.score()
	if r.mode == RunState.MODE_HUNT and r.result == "geschafft":
		score = RunState.HUNT_SECTORS + 1  # alle Sektoren geschafft
	var changed := false
	var keys := [r.mode]
	if r.difficulty().get("own_record", false):
		keys.append(record_key(r.mode, str(r.loadout.get("difficulty", ""))))  # eigener Rekord (Wahnsinn)
	for key: String in keys:
		if score > int(data.get(key, 0)):
			data[key] = score
			changed = true
	if changed:
		var f := FileAccess.open(HIGHSCORE_PATH, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(data))


## Schlüssel in user://highscore.json für den eigenen Rekord eines Schwierigkeitsgrads.
static func record_key(p_mode: String, difficulty_id: String) -> String:
	return "%s_%s" % [p_mode, difficulty_id]


func to_title() -> void:
	Sfx.stop_loops()
	get_tree().change_scene_to_file(TITLE_SCENE)


func to_ship() -> void:
	get_tree().change_scene_to_file(SHIP_SCENE)


## Beim Verlassen der App sichern, außer mitten im Kampf oder Sprung.
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if run != null and can_save:
			save()
