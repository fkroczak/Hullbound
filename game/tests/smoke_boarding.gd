extends SceneTree
## Rauchtest fürs Entern im echten Schiffsbildschirm (ohne Fenster):
##   godot --headless --path game --script res://tests/smoke_boarding.gd
## Startet einen Run, baut Teleporter und Droiden-Bay ein, erzwingt einen Kampf gegen einen
## enternden Plünderer, beamt hinüber und zurück und lässt den Kampf laufen. Prüft nur, dass dabei
## keine Skriptfehler auftreten (Ausgabe auf SCRIPT ERROR prüfen) und meldet den Verlauf.

var screen: Node
var frames := 0
var step := 0


func _initialize() -> void:
	Engine.time_scale = 4.0
	var game: Node = root.get_node("Game")
	game.run = RunState.new(4711, RunState.MODE_HUNT, {"difficulty": "schwer"})  # Grundwerte
	var run: RunState = game.run
	run.ship.get_system("reaktor").capacity = 14
	run.ship.install_module("teleporter", 2)
	run.ship.install_module("droiden", 2)
	run.ship.add_power("teleporter")
	run.ship.add_power("teleporter")
	run.ship.add_power("droiden")
	run.ship.add_power("droiden")
	screen = load("res://scenes/ship.tscn").instantiate()
	root.add_child(screen)


func _process(_delta: float) -> bool:
	frames += 1
	if screen and screen._auto_paused:
		screen._auto_paused = false  # niemand tippt: Auto-Pause nach der Vorwarnung lösen
		screen._apply_pause()
	if frames == 120 and step == 0:
		step = 1
		_force_battle()
	elif step == 1 and frames == 200:
		step = 2
		var tele: int = screen.state.layout.room_of_system("teleporter")
		for i in 2:
			screen.state.order_move(screen.state.crew[i], tele)
	elif step == 2 and frames == 500:
		step = 3
		screen.battle.boarding.charge = 1.0
		screen._on_teleporter_pressed()
		screen._on_enemy_room(screen.enemy.layout.room_index_by_id("antrieb"))
		print("Drüben: ", screen.state.away.size(), " · Enterer an Bord: ", screen.state.intruders.size())
	elif step == 3 and frames == 900:
		step = 4
		screen.battle.boarding.charge = 1.0
		screen._on_teleporter_pressed()
		print("Zurück, Crew: ", screen.state.crew.size(), " · drüben: ", screen.state.away.size())
	elif step == 4 and frames == 1100:
		step = 5
		if screen.enemy == null:
			print("Kampf schon vorbei (Phase ", screen._phase, "), Kaperung übersprungen")
			return false
		for m: CrewMember in screen.enemy.crew.duplicate():
			screen.enemy.hurt(m, 1000.0)
	elif frames > 1600:
		print("Ende: Phase ", screen._phase, " · Kampf ", screen.battle != null, " · Ergebnis ", screen.run.last_reward, " · Bots ", screen.state.bot_stock)
		return true
	return false


func _force_battle() -> void:
	var enemy := ShipState.new(ShipLayout.load_json("res://data/ships/pluenderer.json"))
	for system in ["cockpit", "waffen", "schilde"]:
		enemy.add_crew("G-" + system, "kithra", enemy.layout.console_of(enemy.layout.room_index_by_id(system)))
	var rng := RandomNumberGenerator.new()
	RunState.equip_boarding(enemy, {"party": 2, "waves": 2}, [["ormok", 1]], rng, {})
	screen.enemy = enemy
	screen.battle = Battle.new(screen.state, enemy)
	screen._phase = "kampf"
	screen.effects.battle = screen.battle
	screen.enemy_view.setup(enemy)
	screen.enemy_view.aim_weapons = screen.state.weapons
	screen.weapon_panel.setup(screen.state, enemy)
	screen.enemy_view.visible = true
	screen.run.pending_battle[screen.run.current] = {}
	screen._layout()
	print("Kampf gestartet")
