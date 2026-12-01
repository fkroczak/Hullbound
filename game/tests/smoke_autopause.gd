extends SceneTree
## Rauchtest Auto-Pause nach der Enterkommando-Warnung (ohne Fenster):
##   godot --headless --path game --script res://tests/smoke_autopause.gd
## Warnung hält an; Tür umschalten lässt die Pause stehen; Antippen einer freien Stelle läuft weiter;
## Crew wählen hält, Befehl läuft weiter. Exit-Code 1 bei Fehlern.

var screen: Node
var frames := 0
var failures := 0


func _initialize() -> void:
	var game: Node = root.get_node("Game")
	game.run = RunState.new(4711)
	screen = load("res://scenes/ship.tscn").instantiate()
	root.add_child(screen)


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		printerr("FEHLER: " + msg)


func _process(_delta: float) -> bool:
	frames += 1
	if frames != 30:
		return false
	Settings.set_value("auto_pause", true)
	screen.pause_button.auto_pause = true
	var enemy := ShipState.new(ShipLayout.load_json("res://data/ships/pluenderer.json"))
	screen.enemy = enemy
	screen.battle = Battle.new(screen.state, enemy)
	screen._phase = "kampf"
	var room: int = screen.state.layout.room_index_by_id("waffen")
	screen._on_boarding_event({"type": "boarding_warning", "room": room})
	check(screen.is_paused(), "Warnung hält nicht an")
	check(str(screen.pause_label.text).contains(Loc.t("AUTO-PAUSE · Tippen: weiter")), "Pause-Hinweis fehlt: " + str(screen.pause_label.text))
	var pair: Array = screen.state.layout.door_list()[0]
	screen.ship_view.tap(screen.ship_view.door_point(pair))
	check(screen.is_paused(), "Tür umschalten hebt die Warn-Pause auf")
	screen.ship_view.tap(Vector2(-400, -400))
	check(not screen.is_paused(), "Antippen einer freien Stelle läuft nicht weiter")
	screen._on_boarding_event({"type": "boarding_warning", "room": room})
	var member: CrewMember = screen.state.crew[0]
	screen.ship_view._set_selection(member, -1)
	check(screen.is_paused(), "Crew wählen hebt die Pause auf")
	screen.ship_view._set_selection(null, room)
	check(not screen.is_paused(), "Nach dem Befehl läuft es nicht weiter")
	# Run-Ende: Protokoll wird geschrieben und im Banner zusammengefasst
	RunLog.dir = "user://test_runlogs_smoke"
	screen.state.hull = 0
	screen.run.result = "verloren"
	screen._show_run_over()
	check(str(screen.banner.text).contains("run-"), "Run-Ende ohne Protokoll: " + str(screen.banner.text))
	check(screen.banner.autowrap_mode != TextServer.AUTOWRAP_OFF, "Ende-Banner bricht lange Zeilen nicht um")
	check(screen.log_button != null and screen.log_button.visible, "Run-Ende ohne Knopf zum Kopieren des Protokolls")
	check(screen.log_button.get_index() > screen.banner.get_index(), "Kopier-Knopf liegt unter dem Banner")
	check(RunLog.latest_file() == screen._log_file, "Neuestes Protokoll ist nicht das gerade geschriebene")
	var exported := RunLog.export_text(screen._log_file)
	check(JSON.parse_string(exported) is Dictionary and not exported.contains("\n"), "Protokoll-Export kein einzeiliges JSON")
	screen._on_log_button()
	var bundle: Variant = JSON.parse_string(RunLog.export_all_text())
	check(bundle is Dictionary and (bundle.runlogs as Array).size() == RunLog.files().size() \
		and str(bundle.runlogs.back().file) == screen._log_file.get_file(), "Bündel aller Protokolle falsch")
	check(RunLog.copy_all_to_clipboard() == RunLog.files().size(), "Alle Protokolle kopieren meldet falsche Anzahl")
	check(screen.log_button.label != Loc.t("PROTOKOLL KOPIEREN"), "Kopier-Knopf meldet nichts")
	for f in DirAccess.get_files_at(RunLog.dir):
		DirAccess.remove_absolute(RunLog.dir.path_join(f))
	print("Auto-Pause-Rauchtest: %d Fehler" % failures)
	quit(1 if failures > 0 else 0)
	return true
