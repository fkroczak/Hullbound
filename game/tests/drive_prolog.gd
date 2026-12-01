extends SceneTree
## Spielt den Prolog automatisch durch (Planet, dann an Bord) und speichert Bildschirmfotos.
##   xvfb-run godot --path game --script res://tests/drive_prolog.gd -- <ausgabeordner>
## Bricht mit Exit-Code 1 ab, wenn ein Schritt hängen bleibt.

var out := "user://prolog_shots"
var shot := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	_drive.call_deferred()


func _wait(frames := 1) -> void:
	for i in frames:
		await process_frame


func _snap(name: String) -> void:
	await _wait(3)
	var img := root.get_viewport().get_texture().get_image()
	if img:
		shot += 1
		img.save_png(out.path_join("%02d_%s.png" % [shot, name]))


func _fail(msg: String) -> void:
	printerr("HÄNGT: " + msg)
	quit(1)


## Wartet (in Spielzeit), bis cond wahr ist.
func _until(cond: Callable, seconds := 90.0, what := "") -> bool:
	var t := 0
	while not cond.call():
		await _wait(1)
		t += 1
		if t > seconds * 60:
			_fail(what)
			return false
	return true


func _drive() -> void:
	Engine.time_scale = 4.0
	root.get_node("Game").start_prolog()
	await _wait(10)
	var screen: Node = current_scene
	var coach = screen.coach
	var planet = screen.planet
	var view = screen.view
	await _snap("planet_start")
	coach._advance()  # signal
	view.select(planet.crew[0])
	await _until(func() -> bool: return coach.current_id() == "move", 5, "select")
	view.tap(Vector2(9.5, 9.5) * 14)
	await _until(func() -> bool: return coach.current_id() == "pause", 5, "move")
	screen._manual_pause = true
	await _until(func() -> bool: return coach.current_id() == "unpause", 5, "pause")
	await _snap("planet_pause")
	screen._manual_pause = false
	await _until(func() -> bool: return coach.current_id() == "gas", 5, "unpause")
	await _snap("planet_gas")
	coach._advance()
	# Mara geht oben am Gas vorbei (Logbuch), die anderen unten herum
	planet.order_move(planet.crew[0], Vector2i(16, 1))
	planet.order_move(planet.crew[1], Vector2i(19, 8))
	planet.order_move(planet.crew[2], Vector2i(18, 9))
	await _until(func() -> bool: return coach.current_id() == "fire", 60, "reach")
	await _snap("planet_fire")
	await _until(func() -> bool: return coach.current_id() == "door", 60, "fire")
	planet.order_move(planet.crew[1], Vector2i(19, 7))
	await _snap("planet_door")
	await _until(func() -> bool: return coach.current_id() == "breach", 60, "door")
	planet.order_move(planet.crew[1], Vector2i(21, 8))
	planet.order_move(planet.crew[0], Vector2i(19, 6))
	await _snap("planet_breach")
	await _until(func() -> bool: return coach.current_id() == "person", 60, "breach")
	planet.order_move(planet.crew[1], Vector2i(22, 7))
	await _until(func() -> bool: return coach.current_id() == "ssael1", 60, "person")
	await _snap("planet_ssael")
	for i in 3:
		coach._advance()
	await _snap("planet_alarm")
	coach._advance()  # alarm
	await _snap("planet_heal")
	coach._advance()  # heal
	for m in planet.crew:
		planet.order_move(m, planet.ship_tiles[0])
	await _wait(30)
	await _snap("planet_back")
	await _until(func() -> bool: return is_instance_valid(current_scene) and current_scene.get("coach") != null and current_scene.get("planet") == null, 120, "back")
	await _wait(120)
	var ship: Node = current_scene
	var sc = ship.coach
	await _snap("ship_aboard")
	sc._advance()  # aboard
	ship._tut_power = true
	await _until(func() -> bool: return sc.current_id() == "doors", 10, "power")
	sc._advance()  # doors
	await _until(func() -> bool: return ship.battle != null, 20, "scout battle")
	await _wait(120)
	await _snap("ship_scout")
	sc._advance()  # scout
	ship.battle.set_all_targets(ship.enemy.layout.room_of_system("schilde"))
	await _until(func() -> bool: return sc.current_id() == "win", 10, "target")
	await _until(func() -> bool: return sc.current_id() == "jump", 240, "win")
	await _snap("ship_won")
	# Zerstörte Sprungsysteme repariert nur, wer im Raum steht (sonst hinge der Antrieb)
	for sys_id in ["antrieb", "cockpit"]:
		if ship.state.systems[sys_id].usable() <= 0:
			ship.state.order_move(ship.state.crew[1], ship.state.layout.room_of_system(sys_id))
	if ship.state.operator_of_system("cockpit") == null:
		ship.state.order_move(ship.state.crew[0], ship.state.layout.room_of_system("cockpit"))
	await _until(func() -> bool: return ship.state.jump_ready(), 120, "charge")
	ship._on_jump_requested()
	await _until(func() -> bool: return sc.current_id() == "map", 10, "jump")
	await _snap("ship_map")
	var target: int = ship.run.node().links[0]
	ship._on_map_node(target)
	ship._on_map_node(target)
	await _until(func() -> bool: return sc.current_id() == "done", 60, "map")
	await _snap("ship_done")
	print("PROLOG DURCHGESPIELT, %d Bilder in %s" % [shot, out])
	quit(0)
