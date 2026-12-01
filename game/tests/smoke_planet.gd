extends SceneTree
## Rauchtest für eine Planetenlandung im echten Schiffsbildschirm (ohne Fenster):
##   godot --headless --path game --script res://tests/smoke_planet.gd
## Startet einen Run an einem Planeten-Knoten, spielt die Kette „Giftmond“ bis zur begehbaren Stufe,
## landet mit dem Außenteam, läuft zur Fundstelle und zurück zum Landeplatz. Danach muss die
## nächste Stufe der Kette offen sein. Exit-Code 1 bei Fehlschlag; Ausgabe auf SCRIPT ERROR prüfen.
## Mit Fenster (xvfb-run, ohne --headless) und einem Ordner nach `--` speichert er Bildschirmfotos:
##   xvfb-run godot --path game --script res://tests/smoke_planet.gd -- <ausgabeordner>

var screen: Node
var frames := 0
var step := 0
var ok := false
var out := ""


func _snap(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	var img := root.get_viewport().get_texture().get_image()
	if img:
		img.save_png(out.path_join(name + ".png"))


func _initialize() -> void:
	Engine.time_scale = 4.0
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	var game: Node = root.get_node("Game")
	game.tutorial = true  # nichts speichern
	var run := RunState.new(8)
	for n in run.map.nodes:
		if n.type == "planet":
			run.current = n.id
			break
	run.visited[run.current] = true
	run.node_events[run.current] = "p_giftmond"
	run._open_node_dialog()
	for i in 4:
		run.choose(0)  # Landen, Weiter, Außenteam, Außenteam wählen
	game.run = run
	screen = load("res://scenes/ship.tscn").instantiate()
	root.add_child(screen)


func _process(_delta: float) -> bool:
	frames += 1
	var away = screen._away if screen else null
	if step == 0 and away and frames > 40 and frames < 45:
		_snap("aussenteam_wahl")
	if step == 0 and away and frames >= 45:
		step = 1
		away._land()
		for m in away.planet.crew:
			m.max_hp = 5000.0
			m.hp = 5000.0
		away.planet.order_move(away.planet.crew[0], away.planet.targets[away._goal_key()])
		away.view.last_order = away.planet.crew[0]  # wie nach einem Tipp: Die Karte folgt ihr
		print("Gelandet: ", away.planet.crew.size(), " Leute, Karte ", away.planet.size)
	elif step == 1 and away and not away.got_goal and frames % 60 == 0 and not away.planet.crew.is_empty():
		# wie ein Spieler: nach dem Aufbrechen einer Luke nochmal aufs Ziel tippen
		away.planet.order_move(away.planet.crew[0], away.planet.targets[away._goal_key()])
	elif step == 1 and away and away.got_goal:
		step = 2
		for m in away.planet.crew:
			away.planet.order_move(m, away.planet.ship_tiles[0])
		print("Fund geborgen")
		_snap("aussenteam_karte")
	elif step == 2 and not away:
		step = 3
		var run: RunState = screen.run
		ok = run.away.is_empty() and run._ctx.get("id", "") == "p_giftmond_tanks" and screen.dialog.visible
		_snap("aussenteam_zurueck")
		print("Zurück an Bord, Stufe: ", run._ctx.get("id", ""), " · Dialog sichtbar: ", screen.dialog.visible)
	if step == 3 or frames > 6000:
		print("PLANET-RAUCHTEST ", "OK" if ok else "FEHLGESCHLAGEN (Schritt %d)" % step)
		root.get_node("Game").tutorial = false
		quit(0 if ok else 1)
	return false
