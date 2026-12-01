class_name Prolog
extends RefCounted
## Aufbau des Prologs an Bord (ohne Szenen, damit die Tests ihn prüfen können).


## Ein Jagd-Run auf fester Karte, der keinen Spielstand berührt. Am Startknoten stößt ein
## Jäger-Späher herab (der Kampf beginnt beim Hinweis „scout“, ship_screen.gd); die Nachbarn sind
## ruhig, damit der erste Sprung ohne neuen Kampf endet. `crew_hp`: Lebenspunkte vom Planeten
## (Name -> LP), damit Verletzungen mit an Bord kommen; mindestens MIN_HP_SHARE der vollen LP,
## damit niemand mit 1 LP in den ersten Kampf geht.
const MIN_HP_SHARE := 0.6


static func ship_run(seed_value: int, crew_hp := {}) -> RunState:
	var run := RunState.new(seed_value, RunState.MODE_HUNT)
	for id: int in run.node().links:
		run.map.node(id).type = "leer"
		run.node_events.erase(id)
	run.scripted_enemy = {"ship": RunState.SHIPS_DIR % "jaeger_spaeher", "name": "", "hull_bonus": 0,
		"weapons": [], "shield_bonus": 0, "hunter": true}
	for member in run.ship.crew:
		if crew_hp.has(member.display_name):
			member.hp = clampf(float(crew_hp[member.display_name]), member.max_hp * MIN_HP_SHARE, member.max_hp)
	_seat_pilot(run.ship)
	return run


## Mara sitzt beim Start schon an der Cockpit-Konsole, damit der Sprungantrieb sofort lädt und
## kein „Pilot?“ erscheint. Nur wenn die Konsole frei ist und sie im Cockpitraum steht.
static func _seat_pilot(ship: ShipState) -> void:
	var cockpit := ship.layout.room_of_system("cockpit")
	var console: Variant = ship.layout.console_of(cockpit) if cockpit >= 0 else null
	if console == null or ship.crew.is_empty() or ship.crew_at_tile(console) != null:
		return
	var pilot: CrewMember = ship.crew[0]
	if ship.layout.room_index_at(pilot.tile) != cockpit or pilot.is_moving():
		return
	pilot.tile = console
	pilot.home_tile = console
