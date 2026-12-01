extends SceneTree
## Rauchtest: Im Prolog nehmen nur der Kasten und die Stellen, die er nennt, Taps an.
##   xvfb-run godot --path game --script res://tests/smoke_prolog_gate.gd
## Schickt echte Maus-Ereignisse (wie ein Tipp) und prüft, was im Spiel ankommt.

var _failures := 0


func _initialize() -> void:
	_drive.call_deferred()


func _wait(frames := 1) -> void:
	for i in frames:
		await process_frame


func check(cond: bool, msg: String) -> void:
	if not cond:
		_failures += 1
		printerr("FEHLER: " + msg)


func _tap(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)
		await _wait(2)


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e, true)
	await _wait(2)


func _drive() -> void:
	root.get_node("Game").start_prolog()
	await _wait(10)
	var screen: Node = current_scene
	var coach = screen.coach
	var planet = screen.planet
	var view = screen.view
	var mara = planet.crew[0]
	var mara_pos: Vector2 = view.position + mara.tile_position() * PlanetState.TILE + Vector2(7, 7)

	# Info-Schritt: Figur antippen geht nicht, nur WEITER
	check(coach.current_id() == "signal", "Start nicht beim Notsignal")
	await _tap(mara_pos)
	check(view.selected == null, "Info-Schritt: Figur ließ sich trotz Sperre wählen")
	check(coach._nudge > 0.0, "Gesperrter Tipp: Kasten leuchtet nicht auf")
	await _key(KEY_SPACE)
	check(not screen._manual_pause, "Info-Schritt: Leertaste pausierte trotz Sperre")
	await _tap(coach._next_rect.get_center())
	check(coach.current_id() == "select", "WEITER führte nicht zu „Crew auswählen“")

	# Crew auswählen: Pause-Knopf ist gesperrt, die Figur nicht
	await _tap(screen.pause_button.position + screen.pause_button.size / 2.0)
	check(not screen._manual_pause, "„Crew auswählen“: Pause-Knopf trotz Sperre gedrückt")
	await _tap(mara_pos)
	check(view.selected == mara, "„Crew auswählen“: Figur ließ sich nicht wählen")
	await _wait(5)
	check(coach.current_id() == "move", "Nach dem Wählen nicht bei „Crew bewegen“")

	# Bewegen: Tipp auf die Karte ist frei
	await _tap(view.position + Vector2(9.5, 9.5) * PlanetState.TILE)
	await _wait(5)
	check(coach.current_id() == "pause", "Laufbefehl kam nicht an")

	# Pause: Karte gesperrt, Pause-Knopf frei
	var before = view.last_order
	view.select(planet.crew[1])
	await _tap(view.position + Vector2(3.5, 9.5) * PlanetState.TILE)
	check(view.last_order == before, "„Pause“: Laufbefehl trotz Sperre angenommen")
	await _tap(screen.pause_button.position + screen.pause_button.size / 2.0)
	check(screen._manual_pause, "„Pause“: Pause-Knopf nahm den Tipp nicht an")

	print("PROLOG-SPERRE: %s" % ("OK" if _failures == 0 else "%d Fehler" % _failures))
	quit(1 if _failures > 0 else 0)
