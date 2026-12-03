extends SceneTree
## Rauchtest für die vier Bosse im echten Schiffsbildschirm (ohne Fenster):
##   godot --headless --path game --script res://tests/smoke_bosses.gd
## Kämpft nacheinander gegen Rotzahn, Schleier, Hornisse und das Flaggschiff (eigene Hülle sehr
## hoch), drückt jeweils die Bosshülle unter die Phasengrenzen, zerstört ihn und wählt im Finale
## ein Ende. Prüft nur, dass dabei keine Skriptfehler auftreten (Ausgabe auf SCRIPT ERROR prüfen),
## und meldet den Verlauf.

const FIGHT_FRAMES := 900

var screen: Node
var frames := 0
var sector := 0
var started := 0


func _initialize() -> void:
	Engine.time_scale = 4.0
	var game: Node = root.get_node("Game")
	game.run = RunState.new(2024)
	var run: RunState = game.run
	run.ship.max_hull = 999
	run.ship.hull = 999
	screen = load("res://scenes/ship.tscn").instantiate()
	root.add_child(screen)


func _process(_delta: float) -> bool:
	frames += 1
	if screen._auto_paused:
		screen._auto_paused = false
		screen._apply_pause()
	if screen.cutscene and screen.cutscene.visible:
		print("Zwischensequenz übersprungen")
		screen.cutscene.skip()
	if screen.dialog.visible and screen._phase != "ende":
		print("Dialog: ", screen.run.dialog.get("title", ""), " · Optionen ", screen.run.dialog.get("choices", []).size())
		screen._on_choice(0)
	if frames == 60 or (sector > 0 and screen.battle == null and frames - started > FIGHT_FRAMES + 120 and sector < 4):
		_next_boss()
	elif screen.battle and frames - started == FIGHT_FRAMES / 2:
		screen.enemy.hull = int(screen.enemy.max_hull * 0.3)
		print("Boss %d: Hülle auf 30 %%" % sector)
	elif screen.battle and frames - started == FIGHT_FRAMES:
		var mech: BossMechanic = screen.battle.boss
		print("Boss %d (%s): Kniff %s · Phase %d · getarnt %s · Drohnen %d · Hangar weg %s" % [sector, screen.enemy.layout.display_name,
			mech.kind if mech else "-", mech.phase if mech else -1, mech.cloaked if mech else false,
			mech.drones.size() if mech else 0, mech.hangar_down if mech else false])
		screen.enemy.hull = 0
	if screen._phase == "ende":
		print("Ende: ", screen.run.result, " · ", screen.run.ending, " · Banner: ", screen.banner.text.replace("\n", " / "))
		return true
	return frames > 9000


func _next_boss() -> void:
	sector += 1
	started = frames
	var run: RunState = screen.run
	run.sector = sector
	run.sector_cleared = false
	run.cleared.erase(run.map.boss_id())
	run.current = run.map.boss_id()
	screen._start_battle()
	print("Boss %d gestartet: %s" % [sector, screen.enemy.layout.display_name])
