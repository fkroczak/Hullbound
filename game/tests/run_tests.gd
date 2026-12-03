extends SceneTree
## Logiktests ohne Fenster:
##   godot --headless --path game --script res://tests/run_tests.gd
## Jede Methode, die mit test_ beginnt, wird ausgeführt. Exit-Code 1 bei Fehlern.

const LAYOUT_PATH := "res://data/ships/mensch_frachter.json"
## Startauswahl ohne Auf- und Abschläge der Schwierigkeit (Schwer = Grundwerte), für Tests der Grundregeln.
const BASE := {"difficulty": "schwer"}

var _failures := 0
var _current := ""


func _init() -> void:
	Loc.set_language("de")  # Tests prüfen deutsche Texte, unabhängig von der Systemsprache
	var tests := get_method_list().filter(func(m): return m.name.begins_with("test_"))
	for m in tests:
		_current = m.name
		call(m.name)
	print("%d Tests, %d Fehler" % [tests.size(), _failures])
	quit(1 if _failures > 0 else 0)


func check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FEHLER in %s: %s" % [_current, message])


func _layout() -> ShipLayout:
	return ShipLayout.load_json(LAYOUT_PATH)


func test_layout_is_valid() -> void:
	var layout := _layout()
	check(layout != null, "Layout lädt nicht")
	check(layout.rooms.size() == 12, "12 Räume erwartet, %d gefunden" % layout.rooms.size())
	var errors := layout.validate()
	check(errors.is_empty(), "Layout-Fehler: %s" % ", ".join(errors))


func test_walls_block_movement() -> void:
	var layout := _layout()
	# Lebenserhaltung (5,0) und Schilde (6,0) teilen eine Wand ohne Tür in Zeile 0.
	check(not layout.neighbors(Vector2i(5, 0)).has(Vector2i(6, 0)), "Wand ohne Tür ist durchlässig")
	check(layout.neighbors(Vector2i(5, 1)).has(Vector2i(6, 1)), "Tür in Zeile 1 fehlt")


func test_path_from_engine_to_cockpit() -> void:
	var layout := _layout()
	var path := layout.find_path(Vector2i(0, 0), Vector2i(9, 3))
	check(not path.is_empty(), "Kein Weg vom Antrieb ins Cockpit")
	check(path.back() == Vector2i(9, 3), "Pfad endet nicht am Ziel")
	var prev := Vector2i(0, 0)
	for step in path:
		check(layout.neighbors(prev).has(step), "Ungültiger Schritt %s → %s" % [prev, step])
		prev = step


func test_shuttle_bay_is_not_walkable() -> void:
	var layout := _layout()
	check(not layout.is_walkable(Vector2i(2, 3)), "Shuttlebucht darf nicht begehbar sein")
	check(layout.find_path(Vector2i(0, 0), Vector2i(2, 3)).is_empty(), "Weg in die Shuttlebucht gefunden")


func test_crew_walks_to_room() -> void:
	var state := ShipState.new(_layout())
	var member := state.add_crew("Test", "mensch", Vector2i(9, 3))
	var medbay := state.layout.room_index_by_id("medbay")
	check(state.order_move(member, medbay), "Befehl abgelehnt")
	for i in 300:
		state.update(0.1)
	check(not member.is_moving(), "Crew läuft nach 30 s noch")
	check(state.layout.room_index_at(member.tile) == medbay, "Crew ist nicht in der Medbay")


func test_crew_gets_distinct_tiles() -> void:
	var state := ShipState.new(_layout())
	var room := state.layout.room_index_by_id("schilde")
	var members: Array[CrewMember] = []
	for i in 5:
		members.append(state.add_crew("C%d" % i, "mensch", Vector2i(8, 1 + i)))
	for i in 4:
		check(state.order_move(members[i], room), "Platz %d abgelehnt" % i)
	check(not state.order_move(members[4], room), "Fünfte Figur passt nicht in einen 2×2-Raum")
	var targets := {}
	for i in 4:
		targets[members[i].destination()] = true
	check(targets.size() == 4, "Zwei Figuren haben dasselbe Ziel")


func test_redirect_mid_step() -> void:
	var state := ShipState.new(_layout())
	var member := state.add_crew("Test", "mensch", Vector2i(8, 3))
	state.order_move(member, state.layout.room_index_by_id("cockpit"))
	state.update(0.2)  # halber Schritt Richtung Cockpit
	var next := member.path[0]
	state.order_move(member, state.layout.room_index_by_id("waffen"))
	check(member.path[0] == next, "Angefangener Schritt wurde abgebrochen")
	for i in 300:
		state.update(0.1)
	check(state.layout.rooms[state.layout.room_index_at(member.tile)].id == "waffen", "Crew nicht im Waffenraum")


func _settle(state: ShipState, seconds := 30.0) -> void:
	for i in int(seconds * 10):
		state.update(0.1)


func test_exact_tile_placement() -> void:
	var state := ShipState.new(_layout())
	var member := state.add_crew("A", "mensch", Vector2i(8, 1))
	check(state.order_move_to_tile(member, Vector2i(2, 7)), "Befehl abgelehnt")
	_settle(state)
	check(member.tile == Vector2i(2, 7), "Nicht auf der gewählten Kachel, sondern %s" % member.tile)


func test_occupant_makes_room() -> void:
	var state := ShipState.new(_layout())
	var console: Vector2i = state.layout.console_of(state.layout.room_index_by_id("schilde"))
	var sitter := state.add_crew("Sitzt", "mensch", console)
	var newcomer := state.add_crew("Neu", "mensch", Vector2i(8, 4))
	check(state.order_move_to_tile(newcomer, console), "Befehl abgelehnt")
	check(sitter.destination() != console, "Sitzende Person macht keinen Platz")
	check(state.layout.room_index_at(sitter.destination()) == state.layout.room_index_by_id("schilde"),
		"Sitzende Person verlässt den Raum, obwohl Platz ist")
	_settle(state)
	check(newcomer.tile == console, "Neue Person sitzt nicht an der Konsole")
	check(state.operator_of(state.layout.room_index_by_id("schilde")) == newcomer, "Falsche Person bedient")


func test_free_console_gets_staffed() -> void:
	var state := ShipState.new(_layout())
	var waffen := state.layout.room_index_by_id("waffen")
	var member := state.add_crew("A", "mensch", Vector2i(6, 6))
	_settle(state, 5.0)
	check(state.operator_of(waffen) == member, "Freie Konsole wird nicht besetzt")


func test_most_experienced_takes_console() -> void:
	var state := ShipState.new(_layout())
	var waffen := state.layout.room_index_by_id("waffen")
	var console: Vector2i = state.layout.console_of(waffen)
	var rookie := state.add_crew("Neuling", "mensch", console, {"waffen": 0.0})
	var veteran := state.add_crew("Profi", "mensch", Vector2i(8, 1), {"waffen": 3.0})
	state.order_move(veteran, waffen)
	_settle(state)
	check(state.operator_of(waffen) == veteran, "Erfahrenere Person übernimmt nicht")
	check(state.layout.room_index_at(rookie.tile) == waffen, "Neuling hat den Raum verlassen")


func test_explicit_console_order_is_respected() -> void:
	var state := ShipState.new(_layout())
	var waffen := state.layout.room_index_by_id("waffen")
	var console: Vector2i = state.layout.console_of(waffen)
	var veteran := state.add_crew("Profi", "mensch", console, {"waffen": 3.0})
	var rookie := state.add_crew("Neuling", "mensch", Vector2i(8, 1), {"waffen": 0.0})
	state.order_move_to_tile(rookie, console)
	_settle(state)
	check(state.operator_of(waffen) == rookie, "Ausdrücklicher Befehl wurde überstimmt")
	check(state.layout.room_index_at(veteran.tile) == waffen, "Profi hat den Raum verlassen")


func test_console_builds_experience() -> void:
	var state := ShipState.new(_layout())
	var cockpit := state.layout.room_index_by_id("cockpit")
	var member := state.add_crew("A", "mensch", state.layout.console_of(cockpit))
	_settle(state, 61.0)
	check(member.level("cockpit") == 0, "Lernen an der Konsole zu schnell (Stufe 1 nach einer Minute)")
	_settle(state, 40.0)  # Mensch: 2 min / 1,25 = 96 s je Stufe
	check(member.level("cockpit") == 1, "Nach gut 1,5 Minuten an der Konsole keine Stufe 1")
	for i in 1200:
		state.update(1.0)
	check(member.level("cockpit") == int(CrewMember.MAX_EXPERIENCE), "Erfahrung nicht gedeckelt")


func test_repairing_builds_skill_and_speed() -> void:
	var state := _quiet_state()
	var schilde := state.layout.room_index_by_id("schilde")
	var member := state.add_crew("A", "mensch", state.layout.rooms[schilde].pos)
	var base := member.repair_factor()
	for i in 70:
		state.take_hit(schilde, 0)
		state.get_system("schilde").damage = 2
		state.update(1.0)
	check(member.level(CrewMember.REPAIR_SKILL) >= 1, "Reparieren bringt keine Erfahrung")
	check(member.repair_factor() > base, "Erfahrene Crew repariert nicht schneller")
	check(member.best_system() != CrewMember.REPAIR_SKILL, "Reparatur zählt als Konsolen-System")


func _flee_battle() -> Battle:
	var player := _quiet_state()
	var enemy := _enemy_ship()
	var battle := Battle.new(player, enemy, 3)
	for w in enemy.weapons:
		w.powered = false
	enemy.hull = 1
	return battle


func test_enemy_flees_with_engine_and_pilot() -> void:
	var fled := 0
	for seed_value in range(1, 21):
		var battle := _flee_battle()
		battle._rng.seed = seed_value
		for i in 600:
			battle.update(0.1)
			if battle.outcome != "":
				break
		if battle.outcome == "gegner_entkommen":
			fled += 1
	check(fled >= 2 and fled <= 14, "Gegner flieht nie oder zu oft (%d von 20, erwartet etwa jeder dritte)" % fled)


func test_enemy_cannot_flee_without_engine() -> void:
	var battle := _flee_battle()
	battle.enemy_fleeing = true
	battle._flee_decided = true
	while battle.enemy.remove_power("antrieb"):
		pass
	for i in 900:
		battle.update(0.1)
	check(battle.outcome == "" and battle.enemy.jump_charge == 0.0, "Gegner lädt ohne Energie im Antrieb")


func test_boss_never_flees() -> void:
	var battle := _flee_battle()
	battle.enemy_may_flee = false
	for i in 900:
		battle.update(0.1)
	check(not battle.enemy_fleeing and battle.outcome == "", "Boss flieht")


func test_enemy_escape_gives_no_loot() -> void:
	var run := RunState.new(4)
	var scrap := run.scrap
	run.finish_battle("gegner_entkommen")
	check(run.scrap == scrap and run.result == "" and run.cleared.has(run.current), "Flucht des Gegners falsch verbucht")


func test_crew_hit_is_forgiving() -> void:
	var state := ShipState.new(_layout())
	var member := state.add_crew("A", "mensch", Vector2i(9, 3))
	check(state.crew_near(Vector2(9.6, 3.3), 0.75) == member, "Knapper Treffer neben der Figur zählt nicht")
	check(state.crew_near(Vector2(10.5, 3.0), 0.75) == null, "Treffer zu weit entfernt zählt")


func test_occupied_tile_needs_displace() -> void:
	var state := ShipState.new(_layout())
	var sitter := state.add_crew("Sitzt", "mensch", Vector2i(7, 7))
	var other := state.add_crew("Neu", "mensch", Vector2i(8, 1))
	check(not state.order_move_to_tile(other, Vector2i(7, 7), false), "Besetzte Kachel ohne Verdrängen angenommen")
	check(sitter.destination() == Vector2i(7, 7) and not other.is_moving(), "Abgelehnter Befehl hat etwas verändert")


# --- Energie, Schaden, Kampf ---

const ENEMY_PATH := "res://data/ships/piraten_kutter.json"


func _enemy_ship() -> ShipState:
	var layout := ShipLayout.load_json(ENEMY_PATH)
	var ship := ShipState.new(layout)
	ship.add_crew("Pilot", "mensch", layout.console_of(layout.room_index_by_id("cockpit")))
	ship.add_crew("Schütze", "mensch", layout.console_of(layout.room_index_by_id("waffen")))
	ship.add_crew("Technik", "mensch", layout.console_of(layout.room_index_by_id("schilde")))
	return ship


func test_airlocks_lead_outside() -> void:
	var layout := _layout()
	check(layout.airlocks.size() == 2, "Frachter sollte 2 Luftschleusen haben")
	var rooms := layout.rooms_with_airlock()
	check(rooms.has(layout.room_index_by_id("erweiterung_1")) and rooms.has(layout.room_index_by_id("erweiterung_2")),
		"Luftschleusen in den falschen Räumen")
	var bad := ShipLayout.from_dict({"grid_size": [4, 2], "rooms": [
		{"id": "a", "pos": [0, 0]}, {"id": "b", "pos": [2, 0]}],
		"doors": [[[1, 0], [2, 0]]], "airlocks": [[[1, 0], [1, 0]], [[0, 0], [0, -1]]]})
	var errors := bad.validate()
	check(errors.size() == 1 and "nach draußen" in errors[0], "Schleuse in einen Nachbarraum nicht erkannt: %s" % errors)


func test_enemy_layout_is_valid() -> void:
	var layout := ShipLayout.load_json(ENEMY_PATH)
	var errors := layout.validate()
	check(errors.is_empty(), "Layout-Fehler: %s" % ", ".join(errors))


func test_start_power_fits_reactor() -> void:
	var state := ShipState.new(_layout())
	check(state.reactor_output() == 8, "Reaktor sollte 8 liefern, liefert %d" % state.reactor_output())
	check(state.level("sensoren") == 1, "Sensoren sollten am Start 1 Balken haben (Räume des Gegners sehen)")
	check(state.power_used() == 8, "Startverteilung sollte den Reaktor ausschöpfen, belegt %d" % state.power_used())
	check(state.level("antrieb") == 1, "Antrieb sollte am Start 1 Balken haben (Sprung braucht Energie)")
	check(state.weapons[0].powered and state.weapons[1].powered, "Beide Waffen sollten Energie haben")
	check(state.shield_layers == 1, "Eine Schildschicht erwartet")


func test_power_is_limited() -> void:
	var state := ShipState.new(_layout())
	check(not state.add_power("antrieb"), "Mehr Energie verteilt, als der Reaktor hat")
	check(state.remove_power("schilde"), "Schilde ließen sich nicht herunterfahren")
	check(state.add_power("medbay"), "Freie Energie nicht nutzbar")
	check(not state.add_power("medbay"), "Mehr Energie als Stufen im System")
	check(state.power_free() == 0, "Rechnung stimmt nicht")


func test_weapon_power_toggles_weapons() -> void:
	var state := ShipState.new(_layout())
	check(state.remove_power("waffen"), "Waffe ließ sich nicht abschalten")
	check(state.weapons[0].powered and not state.weapons[1].powered, "Falsche Waffe abgeschaltet")
	check(state.power_free() == 2, "Schwerer Laser sollte 2 Energie freigeben")
	check(state.set_weapon_wanted(1, true), "Waffe ließ sich nicht wieder einschalten")


func test_damage_cuts_power_and_repair_restores_it() -> void:
	var state := ShipState.new(_layout())
	state.fire_chance = 0.0
	state.breach_chance = 0.0
	var schilde := state.layout.room_index_by_id("schilde")
	check(state.take_hit(schilde, 1) == 1, "Systemschaden fehlt")
	check(state.get_system("schilde").power == 1, "Beschädigtes System behält volle Energie")
	check(state.shield_layers == 0, "Schild hält trotz Schaden")
	check(state.hull == state.max_hull - 1, "Hüllenschaden fehlt")
	var member := state.add_crew("Technik", "mensch", Vector2i(6, 0))
	_settle(state, 6.0)
	check(state.get_system("schilde").damage == 0, "Crew im Raum repariert nicht")
	check(state.get_system("schilde").power == 2, "Energie kehrt nach der Reparatur nicht zurück")
	check(member != null, "")


func test_reactor_damage_lowers_output() -> void:
	var state := ShipState.new(_layout())
	state.take_hit(state.layout.room_index_by_id("reaktor"), 2)
	check(state.reactor_output() == 6, "Reaktorschaden senkt die Leistung nicht")
	check(state.power_used() <= 6, "Systeme verbrauchen mehr als der Reaktor liefert")
	check(state.level("lebenserhaltung") == 1 and state.level("schilde") == 2, "Wichtige Systeme zuerst versorgen")


func test_shields_recharge() -> void:
	var state := ShipState.new(_layout())
	state.shield_layers = 0
	_settle(state, 2.0)
	check(state.shield_layers == 0, "Schildwand steht zu schnell wieder (unter 2,6 s)")
	_settle(state, 1.1)
	check(state.shield_layers == 1, "Schild lädt nicht nach")


func test_half_shield_pair_gives_no_layer() -> void:
	var state := _quiet_state()
	state.remove_power("schilde")
	check(state.get_system("schilde").power == 1 and state.max_shield_layers() == 0, "Ein Balken allein ergibt eine Schicht")
	state.add_power("schilde")
	state.take_hit(state.layout.room_index_by_id("schilde"), 1)
	check(state.max_shield_layers() == 0, "Beschädigter Partnerbalken: Schicht hält trotzdem")


func test_evasion_needs_pilot() -> void:
	var state := ShipState.new(_layout())
	state.remove_power("waffen")
	state.add_power("antrieb")
	check(state.evasion() == 0.0, "Ausweichen ohne Pilot")
	state.add_crew("Pilot", "mensch", Vector2i(10, 3))
	check(state.evasion() > 0.0, "Kein Ausweichen mit Pilot und Antrieb")


func test_weapons_fire_and_damage_enemy() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 42)
	var target := battle.enemy.layout.room_index_by_id("waffen")
	battle.set_all_targets(target)
	var seen := {}
	for i in 400:  # 40 s
		battle.update(0.1)
		for e in battle.take_events():
			seen[e.type] = true
	check(seen.has("fire"), "Keine Schüsse")
	check(seen.has("shield"), "Schild des Gegners hat nichts abgefangen")
	check(battle.enemy.hull < battle.enemy.max_hull, "Gegner hat keinen Schaden")


func test_no_target_no_fire() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 1)
	for i in 150:
		battle.update(0.1)
	for p in battle.projectiles:
		check(not p.player, "Spieler feuert ohne Ziel")
	check(battle.enemy.hull == battle.enemy.max_hull, "Gegner beschädigt ohne Ziel")


func test_battle_ends_in_victory() -> void:
	var player := ShipState.new(_layout())
	player.add_crew("Mara", "mensch", Vector2i(7, 7), {"waffen": 3.0})
	var battle := Battle.new(player, _enemy_ship(), 7)
	battle.enemy.hull = 4  # prüft das Kampfende, nicht die Balance
	while battle.enemy.remove_power("waffen"):
		pass
	battle.set_all_targets(battle.enemy.layout.room_index_by_id("schilde"))
	for i in 3000:
		battle.update(0.1)
		if battle.outcome != "":
			break
	check(battle.outcome == "sieg", "Kampf endet nicht mit Sieg, sondern '%s'" % battle.outcome)


func test_enemy_crew_repairs() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 3)
	var antrieb := battle.enemy.layout.room_index_by_id("antrieb")
	battle.enemy.take_hit(antrieb, 1)
	for i in 150:
		battle.update(0.1)
	check(battle.enemy.get_system("antrieb").damage == 0, "Gegner-Crew repariert nicht")


func _lone_flee_battle() -> Battle:
	var battle := _flee_battle()
	battle.enemy_fleeing = true
	battle._flee_decided = true
	while battle.enemy.crew.size() > 1:
		battle.enemy.crew.pop_back()
	for w in battle.player.weapons:
		w.powered = false
	return battle


func test_lone_fleeing_enemy_repairs_engine() -> void:
	# Nur noch ein Crewmitglied auf der Flucht: Antrieb reparieren, nicht im Cockpit pendeln.
	var battle := _lone_flee_battle()
	battle.enemy.take_hit(battle.enemy.layout.room_index_by_id("antrieb"), 1)
	battle.enemy.hull = 1
	for i in 300:
		battle.update(0.1)
		if battle.outcome != "":
			break
	check(battle.enemy.get_system("antrieb").damage == 0, "Einzelner Gegner repariert den Antrieb auf der Flucht nicht")


func test_lone_fleeing_enemy_ignores_weapons() -> void:
	# Waffenschaden hält die Flucht nicht auf: Die Person bleibt im Cockpit und springt.
	var battle := _lone_flee_battle()
	battle.enemy.take_hit(battle.enemy.layout.room_index_by_id("waffen"), 1)
	battle.enemy.hull = 1
	for i in 900:
		battle.update(0.1)
		if battle.outcome != "":
			break
	check(battle.outcome == "gegner_entkommen", "Einzelner Gegner flieht nicht trotz Waffenschaden ('%s')" % battle.outcome)
	check(battle.enemy.get_system("waffen").damage > 0, "Einzelner Gegner repariert auf der Flucht die Waffen")


# --- Waffenziele, Sauerstoff, Feuer, Crew-Gesundheit, Türen ---

func _quiet_state() -> ShipState:
	var state := ShipState.new(_layout())
	state.fire_chance = 0.0
	state.breach_chance = 0.0
	return state


func test_weapons_have_independent_targets() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 5)
	var schilde := battle.enemy.layout.room_index_by_id("schilde")
	var waffen := battle.enemy.layout.room_index_by_id("waffen")
	while battle.enemy.remove_power("waffen"):
		pass  # Gegner feuert nicht, damit keine eigene Waffe ausfällt
	battle.set_weapon_target(0, schilde)
	battle.set_weapon_target(1, waffen)
	var rooms_by_weapon := {}
	for i in 150:
		battle.update(0.1)
		for p in battle.projectiles:
			if p.player:
				rooms_by_weapon[p.weapon] = p.room
	check(rooms_by_weapon.get(0, -1) == schilde, "Waffe 1 schießt nicht auf die Schilde")
	check(rooms_by_weapon.get(1, -1) == waffen, "Waffe 2 schießt nicht auf die Waffen")


func test_weapon_without_target_holds_fire() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 5)
	battle.set_weapon_target(1, battle.enemy.layout.room_index_by_id("waffen"))
	for i in 150:
		battle.update(0.1)
		for p in battle.projectiles:
			check(not p.player or p.weapon == 1, "Waffe ohne Ziel feuert")
	check(battle.player.weapons[0].is_ready(), "Waffe ohne Ziel sollte geladen warten")


func test_airlock_vents_room_and_life_support_refills() -> void:
	var state := _quiet_state()
	var room := state.layout.room_index_at(state.layout.airlocks[0].tile)
	state.toggle_airlock(0)
	_settle(state, 8.0)  # Lebenserhaltung Stufe 1 hält nicht gegen das Vakuum
	check(state.oxygen[room] < 0.05, "Offene Schleuse lässt keinen Sauerstoff ab: %.2f" % state.oxygen[room])
	state.toggle_airlock(0)
	_settle(state, 10.0)
	check(state.oxygen[room] > 0.3, "Lebenserhaltung füllt nicht nach")


func test_doors_control_airflow() -> void:
	var state := _quiet_state()
	state.remove_power("lebenserhaltung")
	var vented := state.layout.room_index_at(state.layout.airlocks[0].tile)  # Erweiterung 1
	var neighbor := state.layout.room_index_by_id("antrieb")
	state.toggle_airlock(0)
	_settle(state, 3.0)
	check(state.oxygen[neighbor] > 0.95, "Geschlossene Tür lässt Luft durch")  # nur der Verbrauch O2_DRAIN
	check(state.toggle_door(Vector2i(1, 1), Vector2i(2, 1)), "Tür lässt sich nicht öffnen")
	_settle(state, 8.0)
	check(state.oxygen[neighbor] < 0.3, "Offene Tür gleicht nicht aus: %.2f" % state.oxygen[neighbor])
	check(state.oxygen[vented] < 0.3, "")


func test_fire_dies_without_oxygen() -> void:
	var state := _quiet_state()
	var tile: Vector2i = state.layout.airlocks[0].tile
	state.start_fire(tile)
	state.toggle_airlock(0)
	_settle(state, 15.0)
	check(state.fires.is_empty(), "Feuer brennt ohne Sauerstoff weiter")


func test_fire_damages_system_and_crew_extinguishes() -> void:
	var state := _quiet_state()
	var schilde := state.layout.room_index_by_id("schilde")
	state.start_fire(Vector2i(6, 1))
	_settle(state, 13.0)
	check(state.get_system("schilde").damage > 0, "Feuer beschädigt das System nicht")
	var member := state.add_crew("Löscher", "mensch", Vector2i(6, 0))
	_settle(state, 20.0)
	check(state.fires_in_room(schilde).is_empty(), "Crew löscht das Feuer nicht")
	check(member.hp < CrewMember.MAX_HP, "Feuer verletzt die Crew nicht")


func test_fire_spreads_only_through_open_doors() -> void:
	var state := _quiet_state()
	state.start_fire(Vector2i(0, 0))
	state.start_fire(Vector2i(1, 0))
	state.start_fire(Vector2i(0, 1))
	state.start_fire(Vector2i(1, 1))
	_settle(state, 60.0)
	for t: Vector2i in state.fires:
		check(state.layout.room_index_at(t) == state.layout.room_index_by_id("antrieb"), "Feuer springt durch eine geschlossene Tür")


func test_breach_leaks_until_repaired() -> void:
	var state := _quiet_state()
	var medbay := state.layout.room_index_by_id("medbay")
	state.start_breach(Vector2i(2, 6))
	_settle(state, 3.0)
	check(state.oxygen[medbay] < 0.8, "Hüllenbruch lässt keine Luft entweichen")
	state.add_crew("Flicker", "mensch", Vector2i(3, 7))
	_settle(state, 6.0)
	check(state.breaches.is_empty(), "Crew flickt den Hüllenbruch nicht")


func test_suffocation_kills_and_reports() -> void:
	var state := _quiet_state()
	state.auto_retreat = false  # sonst geht die Person hinaus (test_crew_leaves_airless_room)
	var member := state.add_crew("Pech", "mensch", Vector2i(3, 1))
	state.toggle_airlock(0)
	var died := false
	for i in 600:  # gut 7 s bis der Raum leer ist, dann gut 33 s Ersticken
		state.update(0.1)
		for e in state.events:
			if e.type == "crew_died":
				died = true
		state.events.clear()
	check(died and not state.crew.has(member), "Crew erstickt nicht")
	check(state.is_crew_dead(), "Ganze Crew tot wird nicht erkannt")


func _count_events(state: ShipState, kind: String, seconds: float) -> int:
	var n := 0
	for i in int(seconds * 10):
		state.update(0.1)
		for e in state.events:
			if e.type == kind:
				n += 1
		state.events.clear()
	return n


func test_crew_leaves_airless_room_and_comes_back() -> void:
	var state := _quiet_state()
	var room := state.layout.room_index_at(Vector2i(3, 1))
	var member := state.add_crew("Luftig", "mensch", Vector2i(3, 1))
	state.toggle_airlock(0)
	var choking := 0
	var retreats := 0
	for i in 100:
		state.update(0.1)
		for e in state.events:
			choking += 1 if e.type == "suffocating" else 0
			retreats += 1 if e.type == "crew_retreat" else 0
		state.events.clear()
	check(state.layout.room_index_at(member.tile) != room, "Crew bleibt im Raum ohne Luft")
	check(retreats == 1, "Rückzug nicht genau einmal gemeldet: %d" % retreats)
	check(choking == 0, "Rechtzeitiger Rückzug sollte keine Erstickungswarnung auslösen")
	check(member.hp > member.max_hp * 0.95, "Crew nimmt beim Rückzug zu viel Schaden: %.0f" % member.hp)
	check(state.oxygen[state.layout.room_index_at(member.tile)] >= ShipState.O2_SAFE, "Ausweichraum hat zu wenig Luft")
	state.toggle_airlock(0)
	_settle(state, 30.0)
	check(member.tile == Vector2i(3, 1), "Crew kehrt nicht an ihren Platz zurück: %s" % member.tile)
	check(member.retreat_tile == Vector2i(-1, -1), "Gemerkter Platz bleibt nach der Rückkehr stehen")


func test_order_into_airless_room_overrides_retreat() -> void:
	var state := _quiet_state()
	var room := state.layout.room_index_at(Vector2i(3, 1))
	var member := state.add_crew("Stur", "mensch", Vector2i(2, 1))
	state.toggle_airlock(0)
	_settle(state, 10.0)
	check(state.layout.room_index_at(member.tile) != room, "Crew ist nicht ausgewichen")
	check(state.order_move(member, room), "Befehl in den Raum ohne Luft abgelehnt")
	check(member.air_order_room == room, "Befehl in schlechte Luft wird nicht als Absicht gemerkt")
	check(member.retreat_tile == Vector2i(-1, -1), "Eigener Befehl löscht den gemerkten Platz nicht")
	var warnings := _count_events(state, "suffocating", 10.0)
	check(state.layout.room_index_at(member.tile) == room, "Eigener Befehl wird vom Rückzug überstimmt")
	check(warnings == 1, "Erstickungswarnung nicht genau einmal: %d" % warnings)
	state.toggle_airlock(0)
	_settle(state, 30.0)
	check(member.air_order_room == -1, "Absicht bleibt, obwohl die Luft wieder reicht")
	state.toggle_airlock(0)
	_settle(state, 10.0)
	check(state.layout.room_index_at(member.tile) != room, "Nach erholter Luft weicht die Crew wieder aus")


func test_order_into_good_air_keeps_retreat() -> void:
	var state := _quiet_state()
	var room := state.layout.room_index_at(Vector2i(3, 1))
	var member := state.add_crew("Posten", "mensch", Vector2i(0, 1))
	check(state.order_move_to_tile(member, Vector2i(3, 1)), "Befehl abgelehnt")
	check(member.air_order_room == -1, "Befehl in gute Luft darf den Rückzug nicht abschalten")
	_settle(state, 5.0)
	state.toggle_airlock(0)
	_settle(state, 10.0)
	check(state.layout.room_index_at(member.tile) != room, "Crew auf Posten weicht der schlechten Luft nicht aus")


func test_crew_patches_breach_in_bad_air() -> void:
	var state := _quiet_state()
	var medbay := state.layout.room_index_by_id("medbay")
	state.start_breach(Vector2i(2, 6))
	state.oxygen[medbay] = ShipState.O2_RETREAT - 0.02
	state.add_crew("Flicker", "mensch", Vector2i(3, 7))
	_settle(state, 6.0)
	check(state.breaches.is_empty(), "Crew gibt das Leck wegen schlechter Luft auf, statt es zu flicken")


func test_suffocating_warns_once_without_refuge() -> void:
	var state := _quiet_state()
	while state.remove_power("lebenserhaltung"):
		pass
	for r in state.oxygen.size():
		state.oxygen[r] = 0.05
	var member := state.add_crew("Gefangen", "mensch", Vector2i(3, 1))
	var warnings := _count_events(state, "suffocating", 5.0)
	check(warnings == 1, "Erstickungswarnung ohne Ausweichraum nicht genau einmal: %d" % warnings)
	check(member.tile == Vector2i(3, 1), "Crew läuft ohne Ausweichraum los")
	check(state.is_suffocating(member), "is_suffocating erkennt Ersticken nicht")


func test_suffocation_takes_over_thirty_seconds() -> void:
	var state := _quiet_state()
	state.auto_retreat = false
	while state.remove_power("lebenserhaltung"):
		pass
	var member := state.add_crew("Zäh", "mensch", Vector2i(3, 1))
	for r in state.oxygen.size():
		state.oxygen[r] = 0.0
	_settle(state, 30.0)
	check(state.crew.has(member), "Mensch erstickt schneller als in 30 s")
	_settle(state, 5.0)
	check(not state.crew.has(member), "Mensch erstickt nicht in 35 s")
	check(state.death_causes.get("Zäh", "") == "sauerstoff", "Todesursache nicht Sauerstoff")


func test_crew_air_shows_worst_crewed_room() -> void:
	var state := _quiet_state()
	var room := state.layout.room_index_at(Vector2i(3, 1))
	state.add_crew("Hier", "mensch", Vector2i(3, 1))
	state.add_crew("Dort", "mensch", Vector2i(8, 2))
	state.oxygen[room] = 0.2
	check(state.average_oxygen() > 0.9, "Schnitt sollte einen leeren Raum kaum zeigen")
	check(is_equal_approx(state.crew_air(), 0.2), "crew_air zeigt nicht den schlechtesten Raum mit Crew: %.2f" % state.crew_air())
	var empty := _quiet_state()
	empty.oxygen[0] = 0.0
	check(is_equal_approx(empty.crew_air(), empty.average_oxygen()), "Ohne Crew sollte crew_air der Schnitt sein")


func test_enemy_crew_does_not_auto_retreat() -> void:
	var run := RunState.new(77, RunState.MODE_HUNT, BASE)
	check(run.ship.auto_retreat, "Eigenes Schiff weicht schlechter Luft nicht aus")
	check(not run.create_enemy().auto_retreat, "Gegner-Crew soll nicht selbst ausweichen (ihre KI stellt sie auf)")


func test_medbay_heals() -> void:
	var state := _quiet_state()
	state.remove_power("waffen")
	check(state.add_power("medbay"), "Medbay bekommt keine Energie")
	var member := state.add_crew("Patient", "mensch", Vector2i(2, 7))
	member.hp = 40.0
	_settle(state, 5.0)
	check(member.hp > 60.0, "Medbay heilt nicht")


func test_hit_hurts_crew_in_room() -> void:
	var state := _quiet_state()
	var member := state.add_crew("Pech", "mensch", Vector2i(6, 6))
	state.take_hit(state.layout.room_index_by_id("waffen"), 2)
	check(member.hp == CrewMember.MAX_HP - 2 * ShipState.HP_PER_HIT, "Treffer verletzt Crew im Raum nicht")


func test_enemy_crew_wipe_is_victory() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 9)
	battle.player.add_crew("Mara", "mensch", Vector2i(10, 3))
	# Keine Luft kommt nach (Lebenserhaltung des Gegners aus), die Schleuse saugt den Rest ab
	battle.enemy.layout.stats["oxygen_regen"] = 0.0
	for i in range(battle.enemy.airlock_open.size()):
		battle.enemy.toggle_airlock(i)
	for pair: Array in battle.enemy.layout.door_list():
		battle.enemy.set_door_open(pair[0], pair[1], true)
	for i in 600:
		battle.update(0.1)
		if battle.outcome != "":
			break
	check(battle.outcome == "gekapert", "Erstickte Gegner-Crew beendet den Kampf nicht als Kaperung: '%s'" % battle.outcome)


func test_crew_shows_activity() -> void:
	var state := _quiet_state()
	var member := state.add_crew("Löscher", "mensch", Vector2i(7, 0))  # Schildkonsole
	state.start_fire(Vector2i(6, 0))
	state.update(0.1)
	check(member.activity == "loeschen" and member.activity_tile == Vector2i(6, 0), "Löschen nicht als Tätigkeit sichtbar")
	check(member.facing == Vector2i.LEFT, "Figur schaut nicht zum Feuer")
	state.fires.clear()
	state.take_hit(state.layout.room_index_by_id("schilde"), 1)
	state.update(0.1)
	check(member.activity == "reparieren", "Reparieren nicht als Tätigkeit sichtbar: '%s'" % member.activity)


func test_jump_needs_engine_and_pilot() -> void:
	var state := _quiet_state()
	_settle(state, 5.0)
	check(state.jump_charge == 0.0, "Sprung lädt ohne Antrieb")
	state.remove_power("waffen")
	state.add_power("antrieb")
	_settle(state, 5.0)
	check(state.jump_charge == 0.0, "Sprung lädt ohne Pilot")
	state.add_crew("Pilot", "mensch", Vector2i(10, 3))
	_settle(state, 10.0)
	check(state.jump_charge > 0.0 and not state.jump_ready(), "Sprung lädt nicht oder ist zu schnell fertig")
	_settle(state, 40.0)
	check(state.jump_ready(), "Sprung nach 50 s mit 2 Balken Antrieb nicht bereit")


func test_jump_ends_battle() -> void:
	var player := ShipState.new(_layout())
	player.add_crew("Pilot", "mensch", Vector2i(10, 3))
	var battle := Battle.new(player, _enemy_ship(), 4)
	check(not battle.player_jump(), "Sprung ohne Ladung möglich")
	player.jump_charge = 1.0
	while player.remove_power("antrieb"):
		pass
	check(not battle.player_jump(), "Sprung ohne Energie im Antrieb möglich")
	player.add_power("antrieb")
	check(battle.player_jump() and battle.outcome == "entkommen", "Geladener Sprung beendet den Kampf nicht")


func test_heavy_enemy_layout_is_valid() -> void:
	var layout := ShipLayout.load_json("res://data/ships/piraten_kutter_schwer.json")
	check(layout.validate().is_empty(), "Schwerer Kutter: Layout-Fehler")
	var ship := ShipState.new(layout)
	check(ship.max_shield_layers() == 1, "Schwerer Kutter: eine Schildschicht (zwei sind mit 6 Reaktorbalken kaum zu knacken)")
	check(ship.weapons.size() == 3 and ship.weapons.all(func(w: Weapon) -> bool: return w.powered), "Schwerer Kutter: drei Waffen mit Energie")


# --- Sternenkarte und Run ---


func test_star_map_is_connected_and_planar() -> void:
	for seed_value in range(1, 60):
		var map := StarMap.generate(seed_value)
		var count := map.nodes.size()
		check(count >= StarMap.MIN_NODES and count <= StarMap.MAX_NODES, "Seed %d: %d Systeme" % [seed_value, count])
		check(map.node(map.start_id()).type == "start" and map.node(map.boss_id()).type == "boss", "Seed %d: Start oder Boss fehlt" % seed_value)
		var steps := map.distance(map.start_id(), map.boss_id())
		check(steps >= StarMap.MIN_PATH and steps <= StarMap.MAX_PATH, "Seed %d: kürzester Weg %d Sprünge" % [seed_value, steps])
		for n in map.nodes:
			check(map.distance(map.start_id(), n.id) >= 0, "Seed %d: Knoten %d unerreichbar" % [seed_value, n.id])
			check(not n.links.has(n.id), "Seed %d: Knoten %d mit sich selbst verbunden" % [seed_value, n.id])
			for to: int in n.links:
				check(map.node(to).links.has(n.id), "Seed %d: Verbindung %d→%d nur in eine Richtung" % [seed_value, n.id, to])
		# Verbindungen kreuzen sich nicht
		var segs := []
		for n in map.nodes:
			for to: int in n.links:
				if to > n.id:
					segs.append([n.id, to])
		for i in segs.size():
			for j in range(i + 1, segs.size()):
				var p: Array = segs[i]
				var q: Array = segs[j]
				if p[0] in q or p[1] in q:
					continue
				var hit: Variant = Geometry2D.segment_intersects_segment(map.node(p[0]).pos, map.node(p[1]).pos, map.node(q[0]).pos, map.node(q[1]).pos)
				check(hit == null, "Seed %d: Verbindungen %s und %s kreuzen sich" % [seed_value, p, q])


func test_star_maps_differ() -> void:
	var a := StarMap.generate(11)
	var b := StarMap.generate(12)
	var same := a.nodes.size() == b.nodes.size()
	if same:
		for i in a.nodes.size():
			same = same and a.nodes[i].pos.is_equal_approx(b.nodes[i].pos)
	check(not same, "Zwei Seeds ergeben dieselbe Karte")
	var run := RunState.new(5)
	var first := run.map.nodes.duplicate(true)
	run.next_sector()
	check(run.map.nodes != first, "Nächster Sektor hat dieselbe Karte")


func test_star_map_is_deterministic() -> void:
	var a := StarMap.generate(1234)
	var b := StarMap.generate(1234)
	check(a.nodes.size() == b.nodes.size(), "Gleicher Seed, andere Knotenzahl")
	for i in a.nodes.size():
		check(a.nodes[i].pos == b.nodes[i].pos and a.nodes[i].type == b.nodes[i].type and a.nodes[i].links == b.nodes[i].links,
			"Gleicher Seed, anderer Knoten %d" % i)


## Ein Knoten, der nicht mit `id` verbunden ist.
func _unlinked(run: RunState, id: int) -> int:
	for n in run.map.nodes:
		if n.id != id and not run.map.node(id).links.has(n.id):
			return n.id
	return -1


func test_run_jumps_only_along_links_and_back() -> void:
	var run := RunState.new(77)
	run.front = -5.0  # Jäger aus dem Spiel lassen
	var start := run.current
	var linked: int = run.node().links[0]
	run.map.node(linked).type = "leer"
	check(not run.jump_to(_unlinked(run, start)), "Sprung zu einem nicht verbundenen System möglich")
	check(run.jump_to(linked) and run.current == linked and run.jumps_done() == 1, "Sprung zum verbundenen Knoten klappt nicht")
	check(run.can_jump_to(start) and run.jump_to(start) and run.jumps_done() == 2, "Zurückspringen geht nicht")
	check(run.dialog.is_empty() and not run.needs_battle(), "Besuchtes System löst erneut etwas aus")
	run.map.node(linked).type = "kampf"
	run.visited.erase(linked)
	run.jump_to(linked)
	if run.needs_battle():
		check(not run.jump_to(start), "Weiterspringen trotz wartendem Gegner")
		run.finish_battle("sieg")
		check(run.jump_to(start), "Nach dem Sieg geht es nicht weiter")


func test_hull_and_dead_crew_persist_across_jumps() -> void:
	var run := RunState.new(5)
	var ship := run.ship
	var shields := ship.layout.room_index_by_id("schilde")
	ship.take_hit(shields, 2)
	ship.start_fire(Vector2i(6, 0))
	ship.start_breach(Vector2i(7, 1))
	ship.toggle_airlock(0)
	ship.crew[0].hp = 30.0
	var victim := ship.crew[2]
	ship._hurt(victim, 200.0)
	ship.jump_charge = 0.7
	var hull := ship.hull
	check(hull == ship.max_hull - 2, "Treffer hat die Hülle nicht beschädigt")
	var next: int = run.node().links[0]
	run.map.node(next).type = "kampf"  # leere Systeme flicken die Hülle
	run.jump_to(next)
	check(run.ship == ship, "Run hat ein neues Schiff gebaut")
	check(ship.hull == hull, "Hüllenschaden ist nach dem Sprung weg")
	check(ship.crew.size() == 2 and not ship.crew.has(victim), "Gefallene Crew ist wieder da")
	check(ship.jump_charge == 0.0, "Sprungantrieb bleibt geladen")


func test_nothing_repairs_itself_between_fights() -> void:
	var run := RunState.new(5)
	var ship := run.ship
	ship.take_hit(ship.layout.room_index_by_id("medbay"), 1)  # dort steht niemand
	ship.start_fire(Vector2i(6, 0))
	ship.start_breach(ship.layout.room_tiles(ship.layout.room_index_by_id("medbay"))[1])  # niemand dort
	ship.crew[0].hp = 30.0
	var damage := ship.get_system("medbay").damage
	check(damage > 0, "Treffer hat die Medbay nicht beschädigt")
	var next: int = run.node().links[0]
	run.map.node(next).type = "kampf"
	run.jump_to(next)
	check(ship.get_system("medbay").damage == damage, "Systemschaden repariert sich beim Sprung von selbst")
	check(not ship.breaches.is_empty(), "Leck verschwindet beim Sprung")
	check(ship.crew[0].hp == 30.0, "Crew heilt beim Sprung von selbst")
	run.finish_battle("sieg")
	check(ship.get_system("medbay").damage == damage, "Systemschaden repariert sich nach dem Sieg von selbst")
	# Nachbereitung: Wer im Raum steht, repariert, solange Zeit läuft
	var medbay := ship.layout.room_index_by_id("medbay")
	ship.order_move(ship.crew[1], medbay)
	for i in 300:
		ship.update(0.1)
	check(ship.get_system("medbay").damage == 0, "Crew repariert in der Nachbereitung nicht")


func test_energy_setting_survives_jump() -> void:
	var run := RunState.new(5)
	var ship := run.ship
	ship.remove_power("waffen")
	ship.add_power("antrieb")
	var engine := ship.get_system("antrieb").power
	ship.end_combat()
	check(ship.get_system("antrieb").power == engine and engine > 0, "Energieverteilung geht beim Sprung verloren")


func test_enemy_stages_follow_progress() -> void:
	var run := RunState.new(9, RunState.MODE_HUNT, BASE)
	for n in run.map.nodes:
		if n.column <= 3 and n.type != "start":
			var spec := run.enemy_spec(n.id)
			check((spec.ship.ends_with("piraten_kutter.json") or spec.ship.ends_with("pluenderer.json")) and spec.hull_bonus == 0, "Vorne auf der Karte nur Kutter und Plünderer")
	var boss := run.create_enemy(run.map.boss_id())
	check(boss.layout.display_name == "Rotzahn", "Boss in Sektor 1 ist nicht Rotzahn")
	check(boss.max_hull == 26 and boss.hull == 26, "Rotzahn hat nicht 26 Hülle: %d" % boss.max_hull)
	check(boss.crew.size() == 3, "Boss ohne Besatzung")
	var some: int = run.map.nodes[run.map.nodes.size() / 2].id
	check(run.enemy_spec(some) == run.enemy_spec(some), "Gegner am Knoten ist nicht fest")
	run.sector = 2
	var second := run.create_enemy(run.map.boss_id())
	check(second.layout.display_name == "Schleier" and second.max_hull == 26, "Boss im zweiten Sektor ist nicht der Schleier mit 24 + 2 Hülle")


func test_defeat_ends_run_and_boss_leads_to_next_sector() -> void:
	var run := RunState.new(3)
	run.jump_to(run.node().links[0])
	run.pending_battle[run.current] = {}
	run.finish_battle("niederlage")
	check(run.result == "verloren", "Niederlage beendet den Run nicht")
	check(not run.can_jump_to(run.node().links[0]), "Nach der Niederlage geht es weiter")
	run = RunState.new(3)
	run.current = run.map.boss_id()
	check(run.needs_battle() and run.is_boss_battle(), "Boss wartet nicht")
	run.finish_battle("entkommen")
	check(run.fleeing and not run.needs_battle() and run.can_jump_to(run.node().links[0]), "Nach der Flucht geht der Sprung nicht")
	run.fleeing = false  # wie nach Weg- und Zurückspringen
	check(run.needs_battle() and run.result == "", "Nach der Flucht vor dem Boss ist der Boss weg")
	var fuel := run.fuel
	run.finish_battle("sieg")
	check(run.sector_cleared and run.result == "" and run.fuel > fuel, "Boss-Sieg führt nicht in den nächsten Sektor oder bringt keinen Treibstoff")
	check(not run.needs_battle() and not run.can_jump_to(run.node().links[0]), "Nach dem Boss geht es auf der alten Karte weiter")
	run.next_sector()
	check(run.sector == 2 and run.current == run.map.start_id() and run.jumps_done() == 0 and not run.sector_cleared, "Nächster Sektor beginnt nicht am Start")
	check(run.front == RunState.FRONT_START, "Jägerfront beginnt nicht von vorn")
	run.sector = RunState.HUNT_SECTORS
	run.current = run.map.boss_id()
	run.finish_battle("sieg")
	check(run.result == "" and not run.dialog.is_empty() and run.dialog.title == "Haven Prime", "Nach dem letzten Boss kommt kein Finale")
	check(run.choose(0) and run.result == "geschafft" and run.ending == "konkordat", "Finale: Übergabe ans Konkordat beendet den Run nicht")
	check(run.choose(0) and run.dialog.is_empty(), "Finale-Ergebnis lässt sich nicht schließen")


func test_hunter_front_advances_and_attacks() -> void:
	var run := RunState.new(21)
	run.fuel = 50
	var start := run.current
	var next: int = run.node().links[0]
	run.map.node(next).type = "leer"
	run.jump_to(next)
	check(is_equal_approx(run.front, RunState.FRONT_START + run.front_step()), "Front rückt nicht vor")
	check(not run.needs_battle(), "Leeres System vor der Front löst einen Kampf aus")
	# Hin und her springen, bis die Front die Systeme erreicht
	var guard := 0
	while not run.is_overrun(start) and guard < 20:
		run.jump_to(start if run.current != start else next)
		if run.needs_battle():
			run.finish_battle("sieg")
		guard += 1
	check(run.is_overrun(start), "Front erreicht den Start nie")
	var target := start if run.current != start else next
	if run.current == start:
		run.front += 1.0  # beide Systeme sicher hinter der Front
	run.jump_to(target)
	check(run.hunter_battle and run.needs_battle(), "Hinter der Front greifen die Jäger nicht an")
	check(run.create_enemy().layout.display_name == "Jäger-Fregatte", "Gegner hinter der Front ist nicht die Jäger-Fregatte")
	var scrap := run.scrap
	run.finish_battle("sieg")
	check(not run.hunter_battle and not run.needs_battle() and run.scrap > scrap, "Sieg über die Jäger bringt keine Beute oder endet nicht")
	check(run.jumps_until_overrun(run.map.boss_id()) == 0 or run.jumps_until_overrun(run.map.boss_id()) > 0, "Vorwarnung für die Front fehlt")
	var fresh := RunState.new(21)
	var hits := 0
	for k in RunState.HUNT_JUMPS:
		if fresh.is_overrun(fresh.map.boss_id(), RunState.FRONT_START + k * RunState.FRONT_STEP):
			hits += 1
	check(hits == 0, "Front erreicht den Boss vor %d Sprüngen" % RunState.HUNT_JUMPS)
	check(fresh.is_overrun(fresh.map.boss_id(), RunState.FRONT_START + (RunState.HUNT_JUMPS + 1) * RunState.FRONT_STEP), "Front erreicht den Boss nach 11 Sprüngen nicht")


func test_endless_mode_has_exit_and_no_front() -> void:
	var run := RunState.new(31, RunState.MODE_ENDLESS)
	check(run.map.count_type("boss") == 0 and run.map.node(run.map.exit_id()).type == "ausgang", "Endlos-Karte ohne Ausgang oder mit Boss")
	run.front = 5.0
	check(not run.is_overrun(run.map.exit_id()), "Front im Endlos-Modus")
	# Direkt neben den Ausgang stellen und hineinspringen
	var exit_id := run.map.exit_id()
	run.current = run.map.node(exit_id).links[0]
	run.map.node(run.current).type = "leer"
	run.fuel = 5
	check(run.jump_to(exit_id), "Sprung zum Ausgang nicht möglich")
	# Erst ankommen, dann mit eigenem Sprung in den nächsten Sektor
	check(run.sector == 1 and run.current == exit_id and run.sector_cleared, "Am Ausgang nicht angekommen oder Sektor nicht geschafft")
	check(not run.can_jump_to(run.node().links[0]), "Am geschafften Ausgang noch Sprünge auf der alten Karte möglich")
	# Auch dieser Sprung kostet Treibstoff; ohne Treibstoff hilft das Notsignal
	run.fuel = 0
	check(not run.leave_sector() and run.sector == 1, "Sektorsprung ohne Treibstoff möglich")
	check(run.can_send_distress(), "Am Ausgang ohne Treibstoff kein Notsignal")
	run.fuel = 2
	check(run.leave_sector(), "Sektorsprung mit Treibstoff nicht möglich")
	check(run.fuel == 1, "Sektorsprung kostet keinen Treibstoff")
	check(run.sector == 2 and run.current == run.map.start_id() and run.score() == 2 and not run.sector_cleared, "Sprung führt nicht in Sektor 2")


func test_hits_damage_systems_only_by_chance() -> void:
	var ship := _quiet_state()
	var room := ship.layout.room_index_by_id("waffen")
	var laser := Weapon.create("pulslaser")
	var heavy := Weapon.create("schwerer_laser")
	check(laser.system_chance < heavy.system_chance, "Schwerlaser trifft Systeme nicht häufiger als der Pulslaser")
	var damaged := 0
	for i in 200:
		ship.systems["waffen"].damage = 0
		ship.hull = ship.max_hull
		if ship.take_hit(room, 1, laser) > 0:
			damaged += 1
	check(ship.hull == ship.max_hull - 1, "Treffer kostet keine Hülle")
	check(damaged > 30 and damaged < 100, "Pulslaser beschädigt das System %d von 200 Mal (erwartet etwa 60)" % damaged)


func test_species_change_crew() -> void:
	var ship := _quiet_state()
	var human := ship.add_crew("Mensch", "mensch", Vector2i(6, 6))
	var rock := ship.add_crew("Stein", "petrani", Vector2i(6, 7))
	var bot := ship.add_crew("Bot", "androide", Vector2i(8, 1))
	check(rock.max_hp == 140.0 and rock.hp == 140.0 and rock.speed < human.speed, "Petrani-Werte fehlen")
	check(bot.repair_factor() > human.repair_factor() and not bot.breathes(), "Androiden-Werte fehlen")
	check(CrewMember.new("X", "gibtsnicht", Vector2i.ZERO).species == "mensch", "Unbekannte Spezies wird nicht zum Menschen")
	# Feuer und Luft
	var room := ship.layout.room_index_at(rock.tile)
	ship.oxygen[room] = 0.0
	for t in ship.layout.room_tiles(room):
		ship.fires[t] = 1.0
	ship._update_crew_health(1.0)
	check(rock.hp == 140.0, "Petrani nehmen Schaden durch Feuer oder Luftmangel")
	check(human.hp < CrewMember.MAX_HP, "Mensch nimmt keinen Schaden")
	check(Species.ids().size() == 6, "Nicht sechs Spezies")
	for id in Species.ids():
		check(not Species.traits(id).is_empty() and (Species.value(id, "names", []) as Array).size() >= 3, "%s ohne Texte oder Namen" % id)


func test_captain_is_marked() -> void:
	var run := RunState.new(4)
	var captains := run.ship.crew.filter(func(m: CrewMember) -> bool: return m.is_captain())
	check(captains.size() == 1 and captains[0].display_name == "Mara Voss", "Captain nicht markiert")
	check(run.ship.crew[1].best_system() == "waffen", "Bestes System falsch")


func test_drive_charges_faster_outside_combat() -> void:
	var run := RunState.new(4)
	var ship := run.ship
	check(not ship.in_combat, "Schiff startet im Kampfmodus")
	while ship.remove_power("antrieb"):
		pass
	for i in 30:
		ship.update(0.1)
	check(ship.jump_charge == 0.0, "Antrieb lädt ohne Energie")
	ship.add_power("antrieb")
	for i in 100:
		ship.update(0.1)
	check(ship.jump_charge >= 0.6, "Antrieb lädt außerhalb des Kampfs nicht (%.2f nach 10 s)" % ship.jump_charge)
	check(ship.weapons.all(func(w: Weapon) -> bool: return w.charge == 0.0), "Waffen laden außerhalb des Kampfs")
	var enemy := run.create_enemy(run.map.boss_id())
	Battle.new(ship, enemy, 1)
	check(ship.in_combat, "Kampf schaltet nicht in den Kampfmodus")
	run.finish_battle("entkommen")
	check(not ship.in_combat, "Nach dem Kampf bleibt der Kampfmodus")


## Run mit offenem Ereignis (ohne Sprung), für Ereignistests.
func _event_run(id: String) -> RunState:
	var run := RunState.new(5)
	run._open_event(id)
	return run


func test_stations_on_every_map() -> void:
	for s in range(1, 40):
		var run := RunState.new(s)
		var map := run.map
		check(map.count_type("haendler") == 2 and map.count_type("reparatur") == 1, "Seed %d: nicht 2 Händler und 1 Reparaturstation" % s)
		for n in map.nodes:
			if n.type == "ereignis":
				check(run.node_events.get(n.id, "") != "", "Seed %d: Ereignisknoten %d ohne Ereignis" % [s, n.id])


func test_events_are_valid() -> void:
	var book := EventBook.load_default()
	check(book.validate().is_empty(), "Ereignisfehler: %s" % ", ".join(book.validate()))
	check(book.ids_in_pool("ereignis").size() >= 10, "Zu wenige Ereignisse")
	check(book.ids_in_pool("notsignal").size() >= 2, "Zu wenige Notsignal-Ereignisse")


func test_jump_costs_fuel_and_distress_without_fuel() -> void:
	var run := RunState.new(21)
	var next: int = run.node().links[0]
	run.map.node(next).type = "leer"
	var fuel := run.fuel
	check(run.jump_to(next) and run.fuel == fuel - 1, "Sprung kostet keinen Treibstoff")
	run.fuel = 0
	check(not run.can_jump_to(run.node().links[0]), "Sprung ohne Treibstoff möglich")
	check(run.can_send_distress() and run.send_distress(), "Kein Notsignal ohne Treibstoff")
	check(not run.dialog.is_empty(), "Notsignal öffnet keinen Dialog")


func test_event_choice_applies_effects() -> void:
	var run := _event_run("wrack_frachter")
	check(run.dialog.choices.size() == 3, "Wrack: 3 Optionen erwartet")
	var fuel := run.fuel
	check(run.choose(1), "Option nicht wählbar")
	check(run.fuel == fuel + 2, "Tanks abzapfen bringt keine 2 Treibstoff")
	check(run.dialog.choices.size() == 1 and "+2 Treibstoff" in run.dialog.text, "Ergebnis zeigt den Effekt nicht")
	run.choose(0)
	check(run.dialog.is_empty() and not run.needs_battle(), "Ergebnis schließt nicht")


func test_event_costs_and_requirements() -> void:
	var run := _event_run("kolonie_reaktor")
	run.scrap = 3
	run._open_event("kolonie_reaktor")
	check(not run.dialog.choices[0].enabled and not run.choose(0), "Spende ohne genug Rohstoffe möglich")
	run.scrap = 12
	run._open_event("kolonie_reaktor")
	check(run.choose(0) and run.scrap == 2 and run.flags.has("kolonie_dank"), "Spende kostet nicht 10 oder setzt kein Ansehen")
	run = _event_run("notsignal_patrouille")
	check(run.dialog.choices.size() == 1, "Gildenoption sichtbar ohne Gildenbrief")
	run.flags["gilde_freund"] = true
	run._open_event("notsignal_patrouille")
	check(run.dialog.choices.size() == 2 and run.dialog.choices[0].special, "Gildenoption fehlt mit Gildenbrief")


func test_event_battle_and_victory_reward() -> void:
	var run := _event_run("piratenzoll")
	run.choose(1)  # Kämpfen
	check(not run.needs_battle(), "Kampf startet vor dem Weiter")
	run.choose(0)
	check(run.needs_battle(), "Ereignis löst keinen Kampf aus")
	var scrap := run.scrap
	run.finish_battle("sieg")
	check(not run.needs_battle() and run.scrap >= scrap + 4, "Siegbeute fehlt: %d -> %d" % [scrap, run.scrap])
	check(run.last_reward != "", "Beute nicht als Text")


func test_shop_prices_and_guild_discount() -> void:
	var run := RunState.new(8)
	run._open_shop()
	run.scrap = 20
	run.fuel = 1
	run._open_shop()
	check(not run.dialog.choices[1].enabled, "Hüllenreparatur bei voller Hülle möglich")
	check(run.choose(0) and run.fuel == 2 and run.scrap == 17, "Treibstoff kostet nicht 3 Rohstoffe")
	run.flags["gilde_freund"] = true
	run.ship.hull -= 10
	run._open_shop()
	check(run.choose(1) and run.scrap == 11 and run.ship.hull == run.ship.max_hull - 5, "Hülle +5 mit Rabatt kostet nicht 6")
	check(run.choose(2) and run.fuel == 1 and run.ship.hull == run.ship.max_hull - 2, "Hülle gegen Treibstoff klappt nicht")
	check(run.choose(run.dialog.choices.size() - 1) and run.dialog.is_empty(), "Ablegen schließt den Händler nicht")


func test_repair_station_goodwill() -> void:
	var run := RunState.new(8)
	run.ship.hull = 10
	run.scrap = 0
	run.flags["kolonie_dank"] = true
	run._open_repair()
	check(run.dialog.choices[0].special and run.dialog.choices[0].enabled, "Gratisreparatur der Kolonie fehlt")
	check(run.choose(0) and run.ship.hull == run.ship.max_hull, "Gratisreparatur repariert nicht komplett")
	check(not run.flags.has("kolonie_dank"), "Gratisreparatur lässt sich mehrfach nutzen")
	run.ship.hull = 20
	run.scrap = 15
	run._open_repair()
	check(run.choose(0) and run.scrap == 5 and run.ship.hull == run.ship.max_hull, "Komplettreparatur kostet nicht 1 je Punkt")


func test_repair_station_fixes_systems() -> void:
	var run := RunState.new(8)
	var ship := run.ship
	ship.take_hit(ship.layout.room_index_by_id("waffen"), 2)
	ship.fires.clear()
	ship.breaches.clear()
	ship.start_breach(Vector2i(7, 1))
	var count := run.ship_damage_count()
	check(count == ship.system_damage() + 1 and count >= 2, "Schäden falsch gezählt: %d" % count)
	ship.hull = ship.max_hull
	run.scrap = 20
	run._open_repair()
	check(run.dialog.choices[1].enabled and not run.dialog.choices[2].enabled, "Systemreparatur nicht wählbar oder Hüllenreparatur bei voller Hülle")
	check(run.choose(1) and run.scrap == 20 - count * 2, "Systemreparatur kostet nicht 2 je Schaden")
	check(run.ship_damage_count() == 0 and ship.breaches.is_empty(), "Station repariert Systeme oder Lecks nicht")


func test_crew_join_and_loss_from_events() -> void:
	var run := RunState.new(8)
	run._apply({"crew_add": 1})
	check(run.ship.crew.size() == 4, "Neue Crew kommt nicht an Bord")
	check(Species.known(run.ship.crew[3].species), "Neue Crew ohne gültige Spezies")
	var tiles := {}
	for m in run.ship.crew:
		tiles[m.tile] = true
	check(tiles.size() == 4, "Neue Crew steht auf einer besetzten Kachel")
	run._apply({"crew_lose": 1})
	check(run.ship.crew.size() == 3 and run.result == "", "Crew-Verlust klappt nicht")
	run._apply({"crew_lose": 3})
	check(run.result == "verloren", "Ohne Crew ist der Run nicht verloren")



func test_fire_keeps_burning_during_jump() -> void:
	var run := RunState.new(5)
	var ship := run.ship
	var room := ship.layout.room_index_by_id("medbay")  # dort steht niemand
	var tiles := ship.layout.room_tiles(room)
	ship.start_fire(tiles[0])
	ship.fires[tiles[0]] = 1.0
	for t in tiles:
		check(ship.crew.all(func(m: CrewMember) -> bool: return m.tile != t), "Testannahme: Medbay ist leer")
	var next: int = run.node().links[0]
	run.map.node(next).type = "kampf"
	run.jump_to(next)
	check(ship.fires.has(tiles[0]), "Feuer geht beim Sprung von selbst aus")
	check(ship.fires[tiles[0]] >= 1.0, "Feuer wird beim Sprung schwächer, obwohl niemand löscht")


# --- Spielstand ---


func _save_paths() -> void:
	SaveGame.path = "user://test_savegame.json"
	SaveGame.backup = "user://test_savegame.bak.json"
	SaveGame.clear()


func _played_run() -> RunState:
	var run := RunState.new(4242)
	var target: int = run.node().links[0]
	run.jump_to(target)
	run.fuel = 3
	run.scrap = 17
	run.flags["gilde_freund"] = true
	run.ship.hull -= 5
	run.ship.systems["schilde"].damage = 1
	run.ship.crew[0].hp = 40.0
	run.ship.crew[0].experience["waffen"] = 2.5
	run.ship.start_breach(run.ship.crew[1].tile)
	run.ship.oxygen[2] = 0.3
	run.cleared[target] = "sieg"
	return run


func test_save_and_load_round_trip() -> void:
	_save_paths()
	var run := _played_run()
	check(SaveGame.save(run), "Speichern fehlgeschlagen")
	var loaded := SaveGame.load_run()
	check(loaded != null, "Spielstand lädt nicht")
	if loaded == null:
		return
	check(loaded.current == run.current, "Position falsch")
	check(loaded.fuel == 3 and loaded.scrap == 17, "Ressourcen falsch")
	check(loaded.flags.has("gilde_freund"), "Ansehen fehlt")
	check(loaded.cleared.get(run.current, "") == "sieg", "Erledigte Systeme fehlen")
	check(loaded.ship.hull == run.ship.hull, "Hülle falsch")
	check(loaded.ship.systems["schilde"].damage == 1, "Systemschaden fehlt")
	check(loaded.ship.crew.size() == run.ship.crew.size(), "Crew-Zahl falsch")
	check(is_equal_approx(loaded.ship.crew[0].hp, 40.0), "Lebenspunkte falsch")
	check(loaded.ship.crew[0].level("waffen") == 2, "Erfahrung fehlt")
	check(loaded.ship.breaches.size() == 1, "Leck fehlt")
	check(is_equal_approx(loaded.ship.oxygen[2], 0.3), "Luft falsch")
	check(loaded.map.nodes.size() == run.map.nodes.size(), "Karte falsch")
	check(loaded.node().links == run.node().links, "Verbindungen falsch")
	check(loaded.enemy_spec(run.node().links[0]) == run.enemy_spec(run.node().links[0]), "Gegner geändert")
	# Zufall läuft gleich weiter
	check(loaded._rng.randi() == run._rng.randi(), "Zufallszustand nicht gespeichert")
	SaveGame.clear()


func test_save_keeps_open_dialog() -> void:
	_save_paths()
	var run := RunState.new(77)
	run._open_shop()
	SaveGame.save(run)
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.dialog.title == "Händler", "Dialog nicht gespeichert")
	check(loaded != null and loaded.choose(loaded.dialog.choices.size() - 1) and loaded.dialog.is_empty(), "Dialog nach Laden nicht bedienbar")
	SaveGame.clear()


func test_older_save_without_new_fields_loads() -> void:
	_save_paths()
	var data := SaveGame.to_dict(_played_run())
	# So könnte ein Stand aus einer älteren Version aussehen: Felder fehlen
	data.run.erase("flags")
	data.run.erase("rng")
	data.ship.erase("fires")
	data.ship.erase("doors")
	data.ship.systems["gibtsnicht"] = {"damage": 2}
	data.ship.weapons.append({"id": "alte_waffe", "wanted": true})
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(JSON.from_native(data)))
	f.close()
	var loaded := SaveGame.load_run()
	check(loaded != null, "Älterer Stand lädt nicht")
	check(loaded != null and loaded.flags.is_empty(), "Fehlende Felder nicht ersetzt")
	check(loaded != null and loaded.ship.weapons.size() == data.ship.weapons.size() - 1, "Unbekannte Waffe nicht übersprungen")
	SaveGame.clear()


func test_broken_or_newer_save_is_never_overwritten() -> void:
	_save_paths()
	var run := _played_run()
	SaveGame.save(run)
	SaveGame.save(run)  # jetzt gibt es auch eine Sicherung
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string("{kaputt")
	f.close()
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.scrap == 17, "Sicherung nicht als Rückfall genutzt")
	# Stand aus einem neueren Build: nicht laden, aber beiseitelegen statt löschen
	var data := SaveGame.to_dict(run)
	data.version = SaveGame.VERSION + 1
	f = FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(JSON.from_native(data)))
	f.close()
	DirAccess.remove_absolute(SaveGame.backup)
	check(SaveGame.load_run() == null, "Neuerer Stand wurde geladen")
	var kept := Array(DirAccess.get_files_at("user://")).filter(func(n: String) -> bool: return n.begins_with("savegame-"))
	check(kept.size() == 2, "Kaputter und neuerer Stand nicht beide beiseitegelegt (%d)" % kept.size())
	for n: String in kept:
		DirAccess.remove_absolute("user://" + n)
	SaveGame.clear()


func test_version_1_save_is_migrated() -> void:
	_save_paths()
	var run := _played_run()
	var data := SaveGame.to_dict(run)
	# So sah ein Stand der Version 1 aus: Spalten, Verbindungen nur nach rechts, kein Modus
	data.version = 1
	for key in ["mode", "sector", "jumps", "total_jumps", "front", "hunter_battle", "sector_cleared"]:
		data.run.erase(key)
	for n: Dictionary in data.run.map.nodes:
		n.column = 3
		n.links = n.links.filter(func(to: int) -> bool: return to > n.id)
	for c: Dictionary in data.ship.crew:
		c.erase("role")
	var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(JSON.from_native(data)))
	f.close()
	var loaded := SaveGame.load_run()
	check(loaded != null, "Stand der Version 1 lädt nicht")
	if loaded == null:
		return
	check(loaded.mode == RunState.MODE_HUNT and loaded.sector == 1 and loaded.jumps_done() == 3, "Modus, Sektor oder Sprünge nicht ergänzt")
	check(is_equal_approx(loaded.front, RunState.FRONT_START + 3 * RunState.FRONT_STEP), "Front nicht aus den Sprüngen berechnet")
	for n in loaded.map.nodes:
		for to: int in n.links:
			check(loaded.map.node(to).links.has(n.id), "Verbindungen nach der Migration nur in eine Richtung")
	check(loaded.ship.crew[0].is_captain(), "Captain nach der Migration nicht markiert")
	SaveGame.clear()


func test_each_mode_has_its_own_slot() -> void:
	_save_paths()
	var hunt := _played_run()
	var endless := RunState.new(99, RunState.MODE_ENDLESS)
	endless.scrap = 55
	check(SaveGame.save(hunt) and SaveGame.save(endless), "Speichern fehlgeschlagen")
	var a := SaveGame.load_run(RunState.MODE_HUNT)
	var b := SaveGame.load_run(RunState.MODE_ENDLESS)
	check(a != null and a.mode == RunState.MODE_HUNT and a.scrap == 17, "Jagd-Slot falsch")
	check(b != null and b.mode == RunState.MODE_ENDLESS and b.scrap == 55, "Endlos-Slot falsch")
	check(SaveGame.summary(RunState.MODE_ENDLESS).get("sector", 0) == 1, "Kurzbeschreibung fehlt")
	SaveGame.clear(RunState.MODE_ENDLESS)
	check(not SaveGame.exists(RunState.MODE_ENDLESS) and SaveGame.exists(RunState.MODE_HUNT), "Löschen trifft den falschen Slot")
	SaveGame.clear()


func test_codex_lists_all_ships_and_species() -> void:
	var ships := Codex.ship_ids()
	check(ships.size() >= 4 and ships[0] == "mensch_frachter", "Lexikon: eigenes Schiff nicht zuerst oder Schiffe fehlen")
	check(Codex.species_ids()[0] == Species.DEFAULT and Codex.species_ids().size() == Species.ids().size(), "Lexikon: Spezies fehlen")
	check(Codex.is_known(Codex.KIND_SHIP, "mensch_frachter") and Codex.is_known(Codex.KIND_SPECIES, "mensch"), "Startereinträge nicht bekannt")
	check(not Codex.discover(Codex.KIND_SPECIES, "mensch"), "Bekannter Eintrag als neu gemeldet")
	for id in ships:
		check(str(Codex.ship(id).get("description", "")) != "", "Schiff ohne Beschreibung: %s" % id)
	for id in Codex.species_ids():
		check(str(Species.value(id, "lore", "")) != "", "Spezies ohne Beschreibung: %s" % id)


func test_settings_have_defaults() -> void:
	for key: String in Settings.DEFAULTS:
		check(typeof(Settings.get_value(key)) == typeof(Settings.DEFAULTS[key]), "Einstellung %s hat falschen Typ" % key)
	check(Settings.speed() > 0.0, "Spieltempo muss positiv sein")
	check(str(Settings.DEFAULTS["music_track"]) == "auto", "Musik steht anfangs auf Auto")


# --- Mehrsprachigkeit ---


func test_loc_german_returns_source_text() -> void:
	Loc.set_language("de")
	check(Loc.t("Händler") == "Händler", "Deutsch muss den Schlüssel selbst liefern")
	check(Loc.t("") == "", "Leerer Text bleibt leer")


func test_loc_english_translates_and_falls_back() -> void:
	Loc.set_language("en")
	check(Loc.t("Händler") == "Trader", "Händler nicht übersetzt: %s" % Loc.t("Händler"))
	check(Loc.t("Sektor %d") % 3 == "Sector 3", "Format nach Übersetzung falsch")
	check(Loc.t("Gibt es nicht 123") == "Gibt es nicht 123", "Fehlende Übersetzung muss den deutschen Text liefern")
	check(Species.display_name("androide") == "Android", "Speziesname nicht übersetzt")
	check(SystemInfo.display_name("schilde") == "Shields", "Systemname nicht übersetzt")
	Loc.set_language("de")


func test_loc_unknown_language_uses_system_language() -> void:
	Loc.set_language("xx")
	check(Loc.LANGUAGES.has(Loc.language()), "Unbekannte Sprache: %s" % Loc.language())
	Loc.set_language("de")


func test_loc_english_table_is_consistent() -> void:
	Loc.set_language("en")
	var table := Loc.table()
	check(table.size() > 300, "Englische Tabelle fehlt oder ist zu klein: %d" % table.size())
	var placeholder := RegEx.create_from_string("%[+\\-0-9.]*[dsf%]")
	for key: String in table:
		var a := placeholder.search_all(key).map(func(m: RegExMatch) -> String: return m.get_string())
		var b := placeholder.search_all(table[key]).map(func(m: RegExMatch) -> String: return m.get_string())
		a.sort()
		b.sort()
		check(a == b, "Platzhalter passen nicht: %s -> %s" % [key, table[key]])
	Loc.set_language("de")


func test_run_dialogs_follow_language() -> void:
	Loc.set_language("en")
	var run := RunState.new(7)
	run._open_shop()
	check(run.dialog.title == "Trader", "Händler-Dialog nicht übersetzt: %s" % run.dialog.title)
	check(run.dialog.choices.back().text == "Undock", "Ablegen nicht übersetzt")
	Loc.set_language("de")



# --- Schiffsausbau ---


func test_system_upgrade_costs_and_limits() -> void:
	var run := RunState.new(5)
	run.scrap = 1000
	var shields := run.ship.get_system("schilde")
	var first := run.system_upgrade_price("schilde")
	check(first == 25, "Erster Schildbalken kostet nicht 25, sondern %d" % first)
	check(run.upgrade_system("schilde") and shields.capacity == 3 and run.scrap == 975, "Schildausbau klappt nicht")
	check(run.system_upgrade_price("schilde") == 35, "Zweiter Balken kostet nicht base + step")
	while run.upgrade_system("schilde"):
		pass
	check(shields.capacity == 8 and run.system_upgrade_price("schilde") == -1, "Schilde gehen über das Maximum")
	check(run.system_upgrade_price("sensoren") == 15, "Sensoren nicht für 15 ausbaubar")
	var free := run.ship.power_free()
	check(run.upgrade_system("reaktor") and run.ship.power_free() == free + 1, "Reaktorausbau bringt keine Energie")
	run.scrap = 0
	check(not run.upgrade_system("antrieb"), "Ausbau ohne Rohstoffe möglich")


func test_no_refit_in_combat() -> void:
	var run := RunState.new(5)
	run.scrap = 1000
	var enemy := run.create_enemy(run.node().links[0])
	var _battle := Battle.new(run.ship, enemy)
	check(not run.can_refit() and not run.upgrade_system("antrieb") and not run.buy_perk("panzerung"), "Ausbau im Kampf möglich")
	run.ship.end_combat()
	check(run.upgrade_system("antrieb"), "Ausbau nach dem Kampf nicht möglich")


func test_perks() -> void:
	var run := RunState.new(5)
	run.scrap = 1000
	var hull := run.ship.max_hull
	check(run.buy_perk("panzerung") and run.ship.max_hull == hull + 6 and run.ship.hull == hull + 6, "Panzerung erhöht die Hülle nicht")
	check(not run.buy_perk("panzerung"), "Perk zweimal kaufbar")
	check(run.buy_perk("zielcomputer") and is_equal_approx(run.ship.perk_value("weapon_speed"), 0.15), "Zielcomputer wirkt nicht")
	check(run.buy_perk("brandschutz") and is_equal_approx(run.ship.fire_factor(), 0.5), "Brandschutz wirkt nicht")
	# Reparaturdrohne: Schaden ohne Crew im Raum wird langsam behoben
	var drone := RunState.new(5)
	drone.scrap = 100
	var sys := drone.ship.get_system("medbay")
	sys.damage = 1
	for i in 100:
		drone.ship.update(0.1)
	check(sys.damage == 1, "Ohne Drohne repariert sich die Medbay selbst")
	check(drone.buy_perk("reparaturdrohne"), "Drohne nicht kaufbar")
	for i in 200:
		drone.ship.update(0.1)
	check(sys.damage == 0, "Drohne repariert die Medbay nicht")


func test_salvage_and_fuel_recycler() -> void:
	var run := RunState.new(5)
	run.scrap = 1000
	run.buy_perk("bergungsgreifer")
	var loot := run._roll_loot({"scrap": [20, 20]})
	check(loot.scrap == 25, "Bergungsgreifer bringt nicht +25 %%: %d" % loot.scrap)
	run.buy_perk("treibstoffrecycler")
	run.fuel = 100
	var free := 0
	for i in 200:
		var before := run.fuel
		run._pay_jump()
		if run.fuel == before:
			free += 1
	check(free > 25 and free < 80, "Treibstoffrecycler spart nicht etwa jeden 4. Sprung: %d von 200" % free)


func test_weapon_slots_and_storage() -> void:
	var ship := RunState.create_player_ship()
	check(ship.weapon_slots() == 3, "Frachter hat nicht 3 Waffenplätze")
	check(ship.add_weapon("bordkanone") and ship.weapons.size() == 3, "Freier Platz wird nicht genutzt")
	check(ship.add_weapon("brandkanone") and ship.stored_weapons == ["brandkanone"], "Volle Plätze: Waffe nicht im Lager")
	check(ship.add_weapon("salvenlaser") and not ship.add_weapon("pulslaser"), "Lager hat nicht 2 Plätze")
	check(not ship.install_weapon(0), "Einbau ohne freien Platz möglich")
	check(ship.store_weapon(0) == false, "Lager voll, trotzdem ausgebaut")
	ship.remove_weapon_at(4)  # Salvenlaser aus dem Lager
	check(ship.store_weapon(0) and ship.weapons.size() == 2 and ship.stored_weapons.size() == 2, "Ausbau ins Lager klappt nicht")
	check(ship.install_weapon(0) and ship.weapons.back().id == "brandkanone", "Einbau aus dem Lager klappt nicht")


func test_shop_weapons_and_crew() -> void:
	var run := RunState.new(12)
	run.scrap = 500
	run._open_shop()
	check(run.is_shop_open(), "Händler nicht offen")
	var goods := run.shop_goods()
	check(goods.weapons.size() == 3, "Nicht 3 Waffen im Angebot: %d" % goods.weapons.size())
	var id: String = goods.weapons[0]
	var before := run.scrap
	check(run.shop_buy_weapon(0) != "" and run.scrap == before - Weapon.price_of(id) and run.ship.all_weapon_ids().has(id), "Waffenkauf klappt nicht")
	check(run.shop_goods().weapons.size() == 2, "Gekaufte Waffe bleibt im Angebot")
	var owned := run.ship.all_weapon_ids()
	before = run.scrap
	check(run.shop_sell_weapon(0) != "" and run.scrap == before + run.sell_price(owned[0]), "Verkauf bringt nicht den halben Preis")
	check(run.ship.all_weapon_ids().size() == owned.size() - 1, "Verkaufte Waffe noch an Bord")
	var crew_before := run.ship.crew.size()
	var hire: Dictionary = run.shop_goods().crew[0]
	check(run.shop_hire(0) != "" and run.ship.crew.size() == crew_before + 1, "Anheuern klappt nicht")
	check(run.ship.crew.back().display_name == hire.name and run.ship.crew.back().species == hire.species, "Falsche Person an Bord")
	run.close_shop()
	check(run.dialog.is_empty() and not run.is_shop_open(), "Ablegen klappt nicht")


func test_shop_sells_random_perks_and_battery() -> void:
	var offered := {}
	var battery := 0
	for s in range(1, 40):
		var run := RunState.new(s)
		run._open_shop()
		var goods := run.shop_goods()
		check(goods.perks.size() == 2, "Nicht 2 Perks im Angebot")
		for p: String in goods.perks:
			offered[p] = true
		if goods.battery:
			battery += 1
	# Array in [] einpacken: sonst gilt es bei % als Argumentliste (Formatfehler ab 2 Einträgen)
	check(offered.size() == Upgrades.perk_ids().size(), "Nicht alle Perks kommen vor: %s" % [offered.keys()])
	check(battery > 5 and battery < 30, "Batterie zu oft oder nie im Angebot: %d von 39" % battery)
	var run := RunState.new(3)
	run.scrap = 500
	run._open_shop()
	var perk: String = run.shop_goods().perks[0]
	check(run.shop_buy_perk(0) != "" and run.ship.has_perk(perk) and run.scrap == 500 - run.perk_price(perk), "Perk-Kauf klappt nicht")
	run.shop_goods().battery = true
	check(run.shop_buy_battery() != "" and run.ship.get_system("batterie") != null, "Batteriekauf klappt nicht")
	check(not run.shop_can_buy_battery(), "Zweite Batterie kaufbar")


func test_last_weapon_cannot_be_sold() -> void:
	var run := RunState.new(12)
	run.ship.remove_weapon_at(0)
	run._open_shop("weapons")
	var stock: int = run._stock().weapons.size()
	check(not run.dialog.choices[stock].enabled, "Letzte Waffe verkaufbar")


func test_save_keeps_refit() -> void:
	_save_paths()
	var run := RunState.new(31)
	run.scrap = 500
	run.upgrade_system("schilde")
	run.upgrade_system("reaktor")
	run.buy_perk("panzerung")
	run.ship.add_weapon("bordkanone")
	run.ship.add_weapon("brandkanone")
	run._open_shop("weapons")
	run.choose(0)
	SaveGame.save(run)
	var loaded := SaveGame.load_run()
	check(loaded != null, "Stand lädt nicht")
	if loaded == null:
		return
	check(loaded.ship.get_system("schilde").capacity == 3 and loaded.ship.get_system("reaktor").capacity == 9, "Ausbau verloren")
	check(loaded.ship.perks == ["panzerung"] and loaded.ship.max_hull == run.ship.max_hull, "Perk verloren")
	check(loaded.ship.all_weapon_ids() == run.ship.all_weapon_ids(), "Waffen oder Lager verloren")
	check(loaded._stock().weapons == run._stock().weapons, "Händlerwaren verloren")
	SaveGame.clear()


func test_scrap_gain_from_loot_and_events() -> void:
	var run := RunState.new(5, RunState.MODE_HUNT, BASE)
	check(is_equal_approx(float(run.rules.get("scrap_gain", 1.0)), 1.15), "scrap_gain ist nicht 1,15")
	var scrap := run.scrap
	run._apply({"scrap": 12})
	check(run.scrap == scrap + 14, "+12 Rohstoffe werden nicht zu +14: %d" % (run.scrap - scrap))
	scrap = run.scrap
	run._apply({"scrap": -4})
	check(run.scrap == scrap - 4, "Verluste werden mit vervielfacht")
	run._open_shop()
	run.scrap = 20
	run._open_shop()
	run.choose(0)
	check(run.scrap == 17, "Kaufpreise ändern sich mit scrap_gain")


func test_player_shield_recharges_faster() -> void:
	var player := RunState.create_player_ship()
	check(is_equal_approx(player.shield_recharge, 2.6), "Frachter lädt Schilde nicht in 2,6 s")
	var enemy := ShipState.new(ShipLayout.load_json("res://data/ships/piraten_kutter.json"))
	check(is_equal_approx(enemy.shield_recharge, ShipState.SHIELD_RECHARGE), "Gegner lädt Schilde schneller")


func test_every_species_has_crew_art() -> void:
	for id in Species.ids():
		check(ResourceLoader.exists(CrewArt.SHEET % id), "Figur fehlt: %s" % id)
		check(ResourceLoader.exists(CrewArt.PORTRAIT % id), "Porträt fehlt: %s" % id)
		var pic := CrewArt.portrait(id)
		var fig := CrewArt.figure_rect(pic)
		check(Rect2(Vector2.ZERO, pic.get_size()).encloses(fig) and fig.size.x >= 20.0, "Figurfläche im Porträt falsch: %s" % id)
		# Crew-Liste: ganze Figur im 20 × 14 großen Feld, nicht größer als halbe Größe
		var sc := CrewArt.figure_scale(pic, Vector2(CrewPanel.FIGURE_W, 14))
		check(sc <= 0.5 and fig.size.x * sc <= CrewPanel.FIGURE_W + 0.01 and fig.size.y * sc <= 14.01, "Figur passt nicht in die Crew-Liste: %s" % id)
	check(CrewArt.sheet("unbekannt") == CrewArt.sheet("mensch"), "Unbekannte Spezies ohne Rückfall")


## Run mit offenem Auftrag: Auftraggeber öffnen und annehmen.
func _quest_run(giver: String, seed := 5) -> RunState:
	var run := RunState.new(seed)
	run.scrap = 50
	run._open_event(giver)
	run.choose(0)
	run.choose(0)
	return run


func test_quest_marks_target_and_concludes_there() -> void:
	var run := _quest_run("auftrag_sonde")
	check(run.quests.size() == 1, "Auftrag nicht vergeben")
	if run.quests.is_empty():
		return
	var target: int = run.quests.keys()[0]
	check(target != run.current and run.map.node(target).type in ["ereignis", "leer"], "Ziel ist kein Ereignis- oder leeres System")
	check(run.is_quest_target(target) and not run.is_overrun(target), "Ziel nicht markiert oder überrannt")
	var d := run.map.distance(run.current, target)
	check(d >= 1, "Ziel nicht erreichbar")
	# direkt hinspringen (Verbindung erzwingen, damit der Test nicht vom Weg abhängt)
	run.map.node(run.current).links.append(target)
	run.fuel = 5
	check(run.jump_to(target), "Sprung zum Ziel klappt nicht")
	check(run.dialog.get("title", "") == "Die verschollene Sonde", "Abschluss öffnet sich nicht: %s" % run.dialog.get("title", ""))
	check(not run.is_quest_target(target), "Auftrag bleibt nach dem Abschluss offen")


func test_quest_chain_with_species_option_and_weapon() -> void:
	var run := _quest_run("auftrag_sonde")
	run._open_event("sonde_abschluss")
	var labels: Array = run.dialog.choices.map(func(c: Dictionary) -> String: return c.text)
	check(not labels.any(func(t: String) -> bool: return t.begins_with("[Veyari]")), "Veyari-Option ohne Veyari sichtbar")
	run.ship.add_crew_anywhere("Ylen", "veyari")
	run._open_event("sonde_abschluss")
	var idx := -1
	for i in run.dialog.choices.size():
		if run.dialog.choices[i].text.begins_with("[Veyari]"):
			idx = i
	check(idx >= 0 and run.dialog.choices[idx].special, "Veyari-Option fehlt oder ist nicht hervorgehoben")
	run.choose(idx)
	run.choose(0)  # Weiter -> Datenkern
	check(run.dialog.get("title", "") == "Der Datenkern", "Folgestufe fehlt")
	var weapons := run.ship.all_weapon_ids().size()
	run.choose(0)
	check(run.ship.all_weapon_ids().size() == weapons + 1 and run.ship.all_weapon_ids().has("salvenlaser"), "Belohnungswaffe fehlt")
	check(run.flags.has("gilde_freund"), "Gildenbrief fehlt")


func test_quest_battle_gives_victory_reward() -> void:
	var run := _quest_run("auftrag_kopfgeld")
	check(run.quests.size() == 1, "Kopfgeld vergeben")
	run._open_event("kopfgeld_versteck")
	run.choose(0)  # sofort angreifen
	run.choose(0)  # Kampf!
	check(run.needs_battle(), "Auftragskampf startet nicht")
	var scrap := run.scrap
	run.finish_battle("sieg")
	check(run.scrap >= scrap + 37, "Kopfgeld zu klein: %d" % (run.scrap - scrap))


func test_quest_lost_when_front_overruns_or_sector_ends() -> void:
	var run := _quest_run("auftrag_mine")
	check(run.quests.size() == 1, "Auftrag nicht vergeben")
	var target: int = run.quests.keys()[0]
	run.front = run.map.node(target).pos.x + 0.5
	run._drop_overrun_quests()
	check(run.quests.is_empty() and run.quest_note != "", "Überranntes Ziel bleibt Auftrag")
	run = _quest_run("auftrag_mine")
	run.next_sector()
	check(run.quests.is_empty() and run.quest_note != "", "Auftrag überlebt den Sektorwechsel")


func test_save_keeps_quests() -> void:
	_save_paths()
	var run := _quest_run("auftrag_konvoi")
	SaveGame.save(run)
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.quests == run.quests, "Auftrag nicht gespeichert")
	SaveGame.clear()


func test_quest_givers_are_in_event_pool() -> void:
	var book := EventBook.load_default()
	var pool := book.ids_in_pool("ereignis")
	for giver in ["auftrag_sonde", "auftrag_kopfgeld", "auftrag_konvoi", "auftrag_mine"]:
		check(pool.has(giver), "Auftraggeber fehlt im Pool: %s" % giver)
	check(not book.ids_in_pool("auftrag").is_empty(), "Keine Abschlussereignisse")
	for id in book.ids_in_pool("auftrag"):
		check(not pool.has(id), "Abschluss im normalen Pool: %s" % id)


func test_quest_deadline_fails_with_consequence() -> void:
	var run := _quest_run("auftrag_seuche")
	check(run.quests.size() == 1, "Fieberschiff vergibt keinen Auftrag")
	if run.quests.is_empty():
		return
	var target: int = run.quests.keys()[0]
	check(run.quest_jumps_left(target) == 3, "Frist nicht 3 Sprünge: %d" % run.quest_jumps_left(target))
	check(run.map.distance(run.current, target) <= 3, "Ziel nicht in der Frist erreichbar")
	var hp := run.ship.crew.map(func(m: CrewMember) -> float: return m.hp)
	run.jumps += 2
	run._expire_quests(-1)
	check(run.quests.size() == 1, "Frist läuft zu früh ab")
	run.jumps += 1  # dritter Sprung, aber nicht ans Ziel
	run._expire_quests(-1)
	check(run.quests.is_empty() and "Frist" in run.quest_note, "Frist läuft nicht ab")
	var after := run.ship.crew.map(func(m: CrewMember) -> float: return m.hp)
	check(after != hp, "Scheitern hat keine Folgen (fail)")


func test_quest_deadline_allows_arrival_on_last_jump() -> void:
	var run := _quest_run("auftrag_ueberlaeufer")
	if run.quests.is_empty():
		check(false, "Überläufer vergibt keinen Auftrag")
		return
	var target: int = run.quests.keys()[0]
	run.jumps += 2  # zwei Umwege, der dritte Sprung muss ans Ziel
	run.map.node(run.current).links.append(target)
	run.fuel = 5
	check(run.jump_to(target) and run.dialog.get("title", "") == "Das Beutelager", "Ankunft mit dem letzten Sprung zählt nicht")


func test_bad_reputation_raises_prices() -> void:
	var run := RunState.new(8)
	run.flags["ruf_schlecht"] = true
	run.scrap = 20
	run._open_shop()
	check(run._price(3) == 3 and run._price(20) == 23, "Aufschlag falsch: %d" % run._price(20))
	check(run._price(8) == 9, "Schlechter Ruf macht Hülle +5 nicht teurer: %d" % run._price(8))
	run.flags["gilde_freund"] = true
	check(run._price(8) == 7, "Gildenbrief und schlechter Ruf verrechnen sich nicht: %d" % run._price(8))


# --- Startausrüstung (Loadout) ---


func test_loadout_empty_is_classic_start() -> void:
	var run := RunState.new(3)
	check(run.ship.max_hull == 30 and run.ship.get_system("reaktor").capacity == 8, "Standardstart: Hülle oder Reaktor falsch")
	check(run.ship.weapons.map(func(w: Weapon) -> String: return w.id) == ["pulslaser", "schwerer_laser"], "Standardstart: Waffen falsch")
	check(run.ship.weapons.all(func(w: Weapon) -> bool: return w.powered), "Standardstart: Waffen ohne Energie")
	var names := run.ship.crew.map(func(m: CrewMember) -> String: return m.display_name)
	check(names == ["Mara Voss", "Jonas Reil", "Ilka Brandt"], "Standardstart: Crew falsch: %s" % [names])
	check(run.scrap == 10 and run.fuel == 6 + 1, "Standardstart (Normal): Rohstoffe oder Treibstoff falsch")
	check(run.loadout.ship == "frachter" and run.loadout.difficulty == "normal", "Standardstart: Auswahl falsch")


func test_loadout_points_rules() -> void:
	var cfg := Loadout.default_config()
	check(Loadout.cost(cfg) == 11 and Loadout.budget(cfg) == 15, "Standardauswahl kostet nicht 11 von 15: %d" % Loadout.cost(cfg))
	check(Loadout.is_valid(cfg, false), "Standardauswahl ungültig: %s" % [Loadout.problems(cfg, false)])
	cfg.perks = ["panzerung", "brandschutz"]
	check(Loadout.remaining(cfg) == -1 and not Loadout.is_valid(cfg, false), "Überzogenes Budget wird nicht erkannt: %d" % Loadout.remaining(cfg))
	cfg.difficulty = "sehr_schwer"
	check(Loadout.is_valid(cfg, false), "Sehr schwer: 17 Punkte reichen nicht")
	cfg.perks = ["panzerung", "brandschutz", "zielcomputer"]
	check(not Loadout.is_valid(cfg, false), "Mehr als 2 Perks erlaubt")
	cfg.perks = []
	cfg.weapons = ["pulslaser", "bordkanone", "bordkanone", "bordkanone"]
	check(not Loadout.is_valid(cfg, false), "Mehr Waffen als Plätze erlaubt")
	cfg.weapons = []
	check(not Loadout.is_valid(cfg, false), "Ohne Waffe erlaubt")
	cfg = Loadout.default_config()
	cfg.crew = ["mensch", "mensch", "mensch"]
	check(Loadout.cost(cfg) == 11 + 2 + 1, "Dritte Person ohne Aufschlag")
	cfg.crew = ["mensch", "mensch", "mensch", "mensch", "mensch"]
	check(not Loadout.is_valid(cfg, false), "Mehr als 4 Crew neben dem Captain erlaubt")


## Fair: Jedes Schiff ist mit seinen Startwaffen und zwei Leuten auf Normal startklar, aber kein
## stärkeres Schiff lässt mehr Punkte übrig als der Frachter (außer dem schwächeren Bergungsfrachter).
func test_loadout_every_ship_fits_normal_budget() -> void:
	var base := Loadout.remaining(Loadout.default_config("frachter"))
	for id in Loadout.ship_ids():
		var cfg := Loadout.default_config(id)
		check(Loadout.is_valid(cfg, false), "%s: Standardauswahl ungültig: %s" % [id, Loadout.problems(cfg, false)])
		var ship := RunState.create_player_ship(cfg)
		check(ship.layout.validate().is_empty(), "%s: Layout ungültig" % id)
		check(ship.reactor_output() >= ship.power_used(), "%s: Startenergie größer als Reaktor" % id)
		check(ship.weapons.all(func(w: Weapon) -> bool: return w.powered), "%s: Startwaffen ohne Energie" % id)
	check(Loadout.remaining(Loadout.default_config("kanone")) < base, "Kanonenfrachter lässt zu viele Punkte übrig")


func test_loadout_variant_crew_and_perks() -> void:
	var cfg := Loadout.default_config("kanone", "sehr_schwer")
	cfg.crew = ["mensch", "ormok", "androide"]
	cfg.perks = ["panzerung"]
	var run := RunState.new(5, RunState.MODE_HUNT, cfg)
	var s := run.ship
	check(s.max_hull == 24 + 6 and s.hull == s.max_hull, "Kanonenfrachter mit Panzerung: Hülle falsch: %d" % s.max_hull)
	check(s.get_system("reaktor").capacity == 9 and s.get_system("waffen").capacity == 4, "Kanonenfrachter: Systeme falsch")
	check(s.layout.stats.get("tint", "") == "#f0b8a8", "Kanonenfrachter: Farbe fehlt")
	check(s.crew.size() == 4 and s.crew[0].role == CrewMember.ROLE_CAPTAIN, "Crew-Anzahl oder Captain falsch")
	check(s.crew[2].species == "ormok" and s.crew[3].species == "androide", "Spezies der Crew falsch")
	var names := {}
	for m in s.crew:
		names[m.display_name] = true
	check(names.size() == 4, "Crew-Namen doppelt")
	check(s.has_perk("panzerung"), "Perk aus der Startauswahl fehlt")
	check(run.fuel == 5, "Sehr schwer: Treibstoff nicht 6 - 1")
	check(run.scrap == 10 + Loadout.leftover_scrap(cfg), "Übrige Punkte werden nicht zu Rohstoffen")
	check(run.system_upgrade_price("reaktor") == 10, "Ausbaupreis zählt nicht ab dem Start der Variante")


func test_difficulty_changes_enemies_and_loot() -> void:
	check(Loadout.difficulty_ids() == ["leicht", "normal", "schwer", "sehr_schwer", "wahnsinn"], "Reihenfolge der Schwierigkeitsgrade falsch")
	var base := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "schwer"))
	var hard := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "sehr_schwer"))
	var normal := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "normal"))
	var easy := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "leicht"))
	for n: Dictionary in base.map.nodes:
		if n.type == "kampf" or n.type == "boss":
			var a: int = base.enemy_spec(n.id).hull_bonus
			# Die Gegnerstufe verschiebt sich mit (spätere Stufen bringen mehr Hülle)
			check(hard.enemy_spec(n.id).hull_bonus >= a + 3, "Sehr schwer: Gegnerhülle nicht höher")
			check(normal.enemy_spec(n.id).hull_bonus <= a - 2 and easy.enemy_spec(n.id).hull_bonus <= a - 5, "Normal/Leicht: Gegnerhülle nicht niedriger")
	check(hard._depth(5) == base._depth(5) + 2 and normal._depth(5) == base._depth(5) - 1 and easy._depth(1) == 0, "Gegnerstufe folgt nicht der Schwierigkeit")
	check(is_equal_approx(easy.scrap_gain(), 1.15 * 1.3) and is_equal_approx(hard.scrap_gain(), 1.15 * 0.85), "Beute-Faktor falsch")
	check(easy.fuel == 9 and normal.fuel == 7 and base.fuel == 6, "Start-Treibstoff folgt nicht der Schwierigkeit")
	check(is_equal_approx(normal.create_enemy().repair_speed, 0.9 * 0.8), "Normal: Gegner reparieren nicht langsamer")


func test_easy_and_normal_soften_hunters() -> void:
	var easy := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "leicht"))
	var normal := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "normal"))
	var hard := RunState.new(77, RunState.MODE_HUNT, Loadout.default_config("frachter", "schwer"))
	check(is_equal_approx(easy.front_step(), 0.08) and easy.hunt_jumps() == 13, "Leicht: Front nicht langsamer (%d Sprünge)" % easy.hunt_jumps())
	check(is_equal_approx(normal.front_step(), 0.09) and normal.hunt_jumps() == 12, "Normal: Front nicht 10 %% langsamer (%d Sprünge)" % normal.hunt_jumps())
	for r: RunState in [easy, normal, hard]:
		check(is_equal_approx(r.hull_damage_factor(), 1.0), "Außerhalb der Jäger-Kämpfe kein Schadensfaktor")
		r.hunter_battle = true
	check(is_equal_approx(easy.hull_damage_factor(), 0.5), "Leicht: Jäger-Schaden nicht halbiert")
	check(is_equal_approx(normal.hull_damage_factor(), 0.75), "Normal: Jäger-Schaden nicht ×0,75")
	check(is_equal_approx(hard.hull_damage_factor(), 1.0), "Schwer: Jäger-Schaden verändert")


## Schwer ist die Mitte (100 %); die Regler für Jäger und Enterer steigen von Leicht bis Wahnsinn gleichmäßig.
func test_difficulty_scales_hunters_and_boarders_evenly() -> void:
	var ids := Loadout.difficulty_ids()
	var fronts := [0.08, 0.09, 0.10, 0.11, 0.12]
	var damage := [0.5, 0.75, 1.0, 1.5, 2.0]
	var sabotage_speed := [0.5, 0.75, 1.0, 1.25, 1.5]
	var waves := [1, 2, 2, 2, 3]
	for i in ids.size():
		var r := RunState.new(3, RunState.MODE_HUNT, Loadout.default_config("frachter", ids[i]))
		check(is_equal_approx(r.front_step(), fronts[i]), "%s: Frontschritt %.3f" % [ids[i], r.front_step()])
		r.hunter_battle = true
		check(is_equal_approx(r.hull_damage_factor(), damage[i]), "%s: Jäger-Schaden ×%.2f" % [ids[i], r.hull_damage_factor()])
		check(absf(1.0 / r.sabotage_time_factor() - sabotage_speed[i]) < 0.001, "%s: Sabotage-Tempo %.3f" % [ids[i], 1.0 / r.sabotage_time_factor()])
		r.sector = 2
		check(int(r._boarding_spec("boss_schleier", 0, true, false).waves) == waves[i], "%s: Boss-Enterwellen" % ids[i])
		if i > 0:
			var prev := RunState.new(3, RunState.MODE_HUNT, Loadout.default_config("frachter", ids[i - 1]))
			check(r.hunt_jumps() <= prev.hunt_jumps(), "%s: Front langsamer als auf der Stufe davor" % ids[i])


func test_landing_choice_warns_about_front() -> void:
	var run := RunState.new(5)
	run._open_event("p_spaeherwrack")
	var land: String = run.dialog.choices[0].text
	check(land.contains("Jäger rücken 1 Sprung vor"), "Landen ohne Hinweis auf die Front: " + land)
	check(not str(run.dialog.choices[1].text).contains("Jäger"), "Weiterfliegen mit Front-Hinweis")
	run.front = run.map.nodes[run.current].pos.x - run.front_step() * 0.5  # nächster Schritt überrennt das System
	run._open_event("p_spaeherwrack")
	check(str(run.dialog.choices[0].text).contains("Jäger holen dich hier ein!"), "Landen ohne Warnung vor dem Einholen: " + str(run.dialog.choices[0].text))
	var endless := RunState.new(5, RunState.MODE_ENDLESS)
	endless._open_event("p_spaeherwrack")
	check(not str(endless.dialog.choices[0].text).contains("Jäger"), "Endlos: Front-Hinweis ohne Front")


func test_insane_difficulty() -> void:
	var base := RunState.new(31, RunState.MODE_HUNT, Loadout.default_config("frachter", "schwer"))
	var mad := RunState.new(31, RunState.MODE_HUNT, Loadout.default_config("frachter", "wahnsinn"))
	check(Loadout.budget(mad.loadout) == 12 and Loadout.is_valid(Loadout.default_config("frachter", "wahnsinn"), false), "Wahnsinn: Frachter passt nicht ins Budget")
	check(mad.fuel == 4 and is_equal_approx(mad.scrap_gain(), 1.15 * 0.7), "Wahnsinn: Treibstoff oder Beute falsch")
	check(is_equal_approx(mad.create_enemy().repair_speed, 0.9 * 1.2), "Wahnsinn: Gegner reparieren nicht schneller")
	# Front: 0,12 statt 0,1 je Sprung, erreicht den Ausgang also früher
	check(is_equal_approx(mad.front_step(), 0.12) and is_equal_approx(base.front_step(), RunState.FRONT_STEP), "Frontschritt falsch")
	check(mad.hunt_jumps() == 9 and base.hunt_jumps() == RunState.HUNT_JUMPS, "Sprünge bis zum Ausgang: %d" % mad.hunt_jumps())
	var exit := mad.map.exit_id()
	check(mad.jumps_until_overrun(exit) <= base.jumps_until_overrun(exit), "Front erreicht den Ausgang nicht früher")
	var to: int = mad.node().links[0]
	mad.jump_to(to)
	check(is_equal_approx(mad.front, RunState.FRONT_START + 0.12), "Front rückt nicht um 0,12 vor")
	# Preise +25 %
	check(mad.shop_price(20) == 25 and base.shop_price(20) == 20, "Händlerpreise folgen nicht der Schwierigkeit")
	check(mad._repair_price(8) == 10, "Reparaturpreise folgen nicht der Schwierigkeit")
	# Bosse haben eine Schildschicht (2 Balken) mehr
	var boss_mad: int = mad.enemy_spec(mad.map.exit_id()).shield_bonus
	var boss_base: int = base.enemy_spec(base.map.exit_id()).shield_bonus
	check(boss_mad == boss_base + 2, "Wahnsinn: Boss ohne zusätzliche Schildschicht: %d gegen %d" % [boss_mad, boss_base])
	# Doppelter Hüllenschaden nur gegen die Jäger
	check(is_equal_approx(mad.hull_damage_factor(), 1.0), "Hüllenschaden ohne Jäger erhöht")
	mad.hunter_battle = true
	check(is_equal_approx(mad.hull_damage_factor(), 2.0) and is_equal_approx(base.hull_damage_factor(), 1.0), "Jäger: Hüllenschaden nicht doppelt")
	var ship := mad.ship
	ship.hull_damage_factor = mad.hull_damage_factor()
	var hull := ship.hull
	ship.take_hit(-1, 2)
	check(ship.hull == hull - 4, "Treffer der Jäger zieht nicht doppelt ab: %d" % (hull - ship.hull))
	ship.end_combat()
	hull = ship.hull
	ship.take_hit(-1, 2)
	check(ship.hull == hull - 2, "Faktor bleibt nach dem Kampf bestehen")


func test_old_difficulty_names_are_migrated() -> void:
	_save_paths()
	for pair in [["normal", "schwer"], ["schwer", "sehr_schwer"], ["leicht", "leicht"], ["", "schwer"]]:
		var run := RunState.new(9, RunState.MODE_HUNT, Loadout.default_config("frachter", "schwer"))
		var data := SaveGame.to_dict(run)
		data.version = 6
		if pair[0] == "":
			data.run.erase("loadout")  # vor Version 6: Standardstart
		else:
			data.run.loadout.difficulty = pair[0]
		var f := FileAccess.open(SaveGame.path, FileAccess.WRITE)
		f.store_string(JSON.stringify(JSON.from_native(data)))
		f.close()
		var loaded := SaveGame.load_run()
		check(loaded != null and loaded.loadout.difficulty == pair[1], "Altes %s wird nicht zu %s" % pair)
	SaveGame.clear()


func test_loadout_survives_save_and_load() -> void:
	SaveGame.path = "user://test_savegame.json"
	SaveGame.backup = "user://test_savegame.bak.json"
	var cfg := Loadout.default_config("bergung", "wahnsinn")
	var run := RunState.new(9, RunState.MODE_HUNT, cfg)
	check(run.ship.get_system("reaktor").capacity == 7 and run.ship.max_hull == 34, "Bergungsfrachter: Werte falsch")
	check(SaveGame.save(run), "Speichern scheitert")
	var loaded := SaveGame.load_run(RunState.MODE_HUNT)
	check(loaded != null, "Laden scheitert")
	if loaded:
		check(loaded.loadout.ship == "bergung" and loaded.loadout.difficulty == "wahnsinn", "Auswahl nicht gespeichert")
		check(loaded.ship.get_system("reaktor").capacity == 7, "Reaktor der Variante nach dem Laden falsch")
		check(loaded.ship.layout.stats.get("tint", "") == "#e8d8b0", "Farbe der Variante nach dem Laden weg")
		check(loaded.scrap == run.scrap, "Rohstoffe nach dem Laden falsch")
	SaveGame.clear(RunState.MODE_HUNT)


func test_piercing_weapons_pass_shields() -> void:
	var player := ShipState.new(_layout())
	var enemy := _enemy_ship()
	var battle := Battle.new(player, enemy, 3)
	enemy.shield_layers = 1
	var laser := Weapon.create("durchschlaglaser")
	check(laser.pierce == 1 and Weapon.create("torpedo").pierce >= 9, "Durchschlag fehlt in den Waffenwerten")
	player.weapons.append(laser)
	var room := enemy.layout.room_index_by_id("waffen")
	battle._resolve({"id": 1, "player": true, "weapon": player.weapons.size() - 1, "room": room, "damage": 2})
	var events := battle.take_events()
	var hit := events.filter(func(e: Dictionary) -> bool: return e.get("type", "") == "hit")
	check(hit.size() == 1 and hit[0].get("pierced", false), "Durchschlaglaser kommt nicht durch eine Schicht")
	check(enemy.shield_layers == 1, "Durchschlag verbraucht die Schildschicht")
	enemy.shield_layers = 2
	battle._resolve({"id": 2, "player": true, "weapon": player.weapons.size() - 1, "room": room, "damage": 2})
	check(enemy.shield_layers == 1, "Zwei Schichten halten den Durchschlaglaser nicht auf")


func test_enemies_get_stronger_deep_in_the_universe() -> void:
	var run := RunState.new(12, RunState.MODE_ENDLESS, BASE)
	check(is_equal_approx(run.create_enemy().repair_speed, 0.9), "Gegner reparieren nicht 10 % langsamer")
	run.sector = 7  # Tiefe ab 18: Durchschlaglaser und eine Schildschicht mehr
	var spec := run.enemy_spec(run.map.start_id())
	check(spec.weapons.has("durchschlaglaser") and spec.shield_bonus == 2, "Tiefe Gegner ohne Zusatzwaffe oder Schild: %s" % spec)
	var enemy := run.create_enemy(run.map.start_id())
	check(enemy.max_shield_layers() == 2, "Zusatzschild ohne Energie")
	for w in enemy.weapons:
		check(w.powered, "Zusatzwaffe %s ohne Energie" % w.id)
	var hunt := RunState.new(12, RunState.MODE_HUNT, BASE)
	hunt.sector = 4
	var boss := hunt.enemy_spec(hunt.map.exit_id())
	check(boss.ship.ends_with("boss_flaggschiff.json") and boss.weapons.has("torpedo"), "Boss in Sektor 4 ist nicht das Flaggschiff mit Torpedo")
	check(hunt.create_enemy(hunt.map.exit_id()).max_shield_layers() == 2, "Flaggschiff ohne zwei Schildschichten")
	# Normal: Die Hornisse verliert ihre Zusatzschicht, das Flaggschiff behält seine zwei
	var easy := RunState.new(12, RunState.MODE_HUNT, {"difficulty": "normal"})
	easy.sector = 3
	check(easy.create_enemy(easy.map.exit_id()).max_shield_layers() == 1, "Normal: Hornisse mit mehr als einer Schildschicht")
	easy.sector = 4
	check(easy.create_enemy(easy.map.exit_id()).max_shield_layers() == 2, "Normal: Flaggschiff ohne zwei Schildschichten")


func test_sensors_reveal_enemy_step_by_step() -> void:
	check(not Sensors.shows_rooms(0) and not Sensors.shows_crew(0) and not Sensors.shows_power(0), "Ohne Sensoren sichtbar")
	check(Sensors.shows_rooms(1) and not Sensors.shows_crew(1), "Stufe 1 zeigt nicht nur die Räume")
	check(Sensors.shows_crew(2) and not Sensors.shows_power(2), "Stufe 2 zeigt nicht die Crew")
	check(Sensors.shows_power(3), "Stufe 3 zeigt keine Energie")
	var run := RunState.new(5)
	run.ship.get_system("sensoren").damage = 1
	run.ship._rebalance()
	check(run.ship.level("sensoren") == 0, "Beschädigte Sensoren zeigen weiter alles")


func test_reactor_goes_to_20() -> void:
	var run := RunState.new(31)
	run.scrap = 10000
	while run.upgrade_system("reaktor"):
		pass
	check(run.ship.get_system("reaktor").capacity == 20, "Reaktor nicht bis 20: %d" % run.ship.get_system("reaktor").capacity)
	check(run.scrap == 10000 - 318, "Reaktor 8 → 20 kostet nicht 318: %d" % (10000 - run.scrap))


func test_all_enemy_ships_are_valid_and_crewable() -> void:
	for id in ["piraten_kutter", "piraten_kutter_schwer", "pluenderer", "kanonenboot", "jaeger_fregatte"]:
		var path := "res://data/ships/%s.json" % id
		var layout := ShipLayout.load_json(path)
		check(layout.validate().is_empty(), "%s: %s" % [id, ", ".join(layout.validate())])
		check(ResourceLoader.exists(layout.sprite_path), "%s: Grafik fehlt" % id)
		for room in ["cockpit", "waffen", "schilde", "antrieb", "reaktor"]:
			check(layout.room_index_by_id(room) >= 0, "%s: Raum %s fehlt" % [id, room])
		for room in ["cockpit", "waffen", "schilde"]:
			check(layout.console_of(layout.room_index_by_id(room)) != null, "%s: keine Konsole in %s" % [id, room])
		var ship := ShipState.new(layout)
		for w in ship.weapons:
			check(w.powered, "%s: %s ohne Energie" % [id, w.id])
		check(ship.max_shield_layers() == 1, "%s: nicht genau eine Schildschicht" % id)
		check(ship.level("antrieb") > 0, "%s: Antrieb ohne Energie (kann nicht fliehen)" % id)


func test_enemy_variety_on_the_map() -> void:
	var seen := {}
	for s in range(1, 30):
		var run := RunState.new(s, RunState.MODE_ENDLESS)
		run.sector = 3
		for n in run.map.nodes:
			if n.type == "kampf":
				seen[str(run.enemy_spec(n.id).ship).get_file().get_basename()] = true
	for id in ["piraten_kutter", "piraten_kutter_schwer", "pluenderer", "kanonenboot"]:
		check(seen.has(id), "%s kommt nie vor" % id)


func test_enemy_rooms_are_shuffled_but_fixed_per_node() -> void:
	var layouts := {}
	for s in range(1, 12):
		var run := RunState.new(s)
		var enemy := run.create_enemy(run.map.node(run.current).links[0])
		check(enemy.layout.validate().is_empty(), "Gemischtes Layout ungültig: %s" % ", ".join(enemy.layout.validate()))
		for sys in ["cockpit", "waffen", "schilde"]:
			var room := enemy.layout.room_of_system(sys)
			check(room >= 0 and enemy.layout.console_of(room) != null and enemy.layout.room_index_at(enemy.layout.console_of(room)) == room, "%s ohne Konsole im eigenen Raum" % sys)
		check(enemy.layout.console_of(enemy.layout.room_of_system("reaktor")) == null, "Reaktor mit Konsole")
		check(enemy.crew.size() == 3, "Crew fehlt")
		layouts[str(enemy.layout.room_of_system("schilde"))] = true
		var again := run.create_enemy(run.map.node(run.current).links[0])
		check(again.layout.room_of_system("schilde") == enemy.layout.room_of_system("schilde"), "Raumverteilung nicht fest je Knoten")
	check(layouts.size() >= 3, "Schilde sitzen fast immer im selben Raum: %s" % [layouts.keys()])


func test_petrani_heal_by_themselves() -> void:
	var state := ShipState.new(_layout())
	var rock := state.add_crew("Quarz-Aun", "petrani", Vector2i(8, 1))
	rock.hp = 50.0
	_settle(state, 20.0)
	check(rock.hp >= 59.0, "Petrani heilen nicht von selbst: %.1f" % rock.hp)


func test_battery_adds_power_and_survives_save() -> void:
	_save_paths()
	var run := RunState.new(31)
	var before := run.ship.reactor_output()
	check(run.ship.install_battery(2), "Batterie lässt sich nicht einbauen")
	check(not run.ship.install_battery(2), "Zweite Batterie eingebaut")
	check(run.ship.reactor_output() == before + 2, "Batterie bringt keine 2 Energie")
	var room := run.ship.layout.room_of_system("batterie")
	check(room >= 0 and str(run.ship.layout.rooms[room].id).begins_with("erweiterung"), "Batterie nicht im Erweiterungsraum")
	run.scrap = 100
	check(run.system_upgrade_price("batterie") == 30 and run.upgrade_system("batterie"), "Batterie nicht für 30 erweiterbar")
	run.ship.take_hit(room, 1)
	run.ship._rebalance()
	check(run.ship.get_system("batterie").damage >= 0, "Batterie nicht beschädigbar")
	SaveGame.save(run)
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.ship.get_system("batterie") != null and loaded.ship.get_system("batterie").capacity == 3, "Batterie nach Laden weg")
	check(loaded != null and loaded.ship.battery_room_id() == run.ship.battery_room_id(), "Batterie in anderem Raum")
	SaveGame.clear()
	var quest := _event_run("konvoi_dank")
	quest.choose(quest.dialog.choices.size() - 1)
	check(quest.ship.get_system("batterie") != null, "Auftrag bringt keine Batterie")


func test_crew_has_gender_and_look() -> void:
	var run := RunState.new(5)
	var genders := run.ship.crew.map(func(m: CrewMember) -> String: return m.gender)
	check(genders == ["w", "m", "w"], "Startcrew Mara/Jonas/Ilka hat falsches Geschlecht: %s" % [genders])
	var seen := {}
	for id in Species.ids():
		for n: String in Species.value(id, "names", []):
			var m := CrewMember.new(n, id, Vector2i.ZERO)
			check(m.look >= 0 and m.look < 3, "Variante außerhalb 0–2")
			check(m.gender == ("w" if (Species.value(id, "names_w", []) as Array).has(n) else "m"), "Geschlecht passt nicht zum Namen %s" % n)
			check(ResourceLoader.exists(CrewArt.SHEET % ("%s_%s%d" % [id, m.gender, m.look])), "Grafik fehlt für %s" % n)
			seen["%s_%s" % [id, m.gender]] = true
	check(seen.size() == Species.ids().size() * 2, "Nicht jede Spezies hat Frauen und Männer")


func test_shop_goods_stay_the_same_on_revisits() -> void:
	_save_paths()
	var run := RunState.new(21, RunState.MODE_ENDLESS)  # ohne Jägerfront, die den Rückweg besetzen würde
	var shop := -1
	for n in run.map.nodes:
		if n.type == "haendler":
			shop = n.id
	var home := run.current
	run.map.node(home).links.append(shop)
	run.map.node(shop).links.append(home)
	run.fuel = 20
	run.scrap = 500
	check(run.jump_to(shop) and run.is_shop_open(), "Händler öffnet nicht")
	var first := run.shop_goods().duplicate(true)
	run.shop_buy_weapon(0)
	var after_buy := run.shop_goods().duplicate(true)
	run.close_shop()
	for i in 3:  # weg und wieder hin, mehrmals
		run.jump_to(home)
		run.close_shop()
		run.jump_to(shop)
		check(run.is_shop_open(), "Händler beim Wiederbesuch zu")
		check(run.shop_goods().weapons == after_buy.weapons and run.shop_goods().perks == after_buy.perks \
			and run.shop_goods().crew == after_buy.crew, "Waren ändern sich beim Wiederbesuch")
		run.close_shop()
	check(after_buy.weapons.size() == first.weapons.size() - 1, "Gekaufte Waffe nicht weg")
	SaveGame.save(run)
	var loaded := SaveGame.load_run(RunState.MODE_ENDLESS)
	check(loaded != null and loaded._stock().weapons == after_buy.weapons, "Waren nach dem Laden anders")
	SaveGame.clear(RunState.MODE_ENDLESS)
	# Perk woanders gekauft: verschwindet aus diesem Angebot
	run.jump_to(shop)
	var perk: String = run.shop_goods().perks[0]
	run.ship.perks.append(perk)
	check(not run.shop_goods().perks.has(perk), "Perk an Bord noch im Angebot")
	run.close_shop()
	run.next_sector()
	check(run.shop_stock.is_empty(), "Neuer Sektor behält alte Waren")


func test_update_version_compare() -> void:
	check(UpdateCheck.is_newer("0.3.23", "0.3.22"), "0.3.23 nicht neuer als 0.3.22")
	check(UpdateCheck.is_newer("0.3.100", "0.3.99"), "Build-Nummer als Text verglichen")
	check(UpdateCheck.is_newer("0.4.1", "0.3.40"), "Neuer Meilenstein nicht neuer")
	check(not UpdateCheck.is_newer("0.3.22", "0.3.22"), "Gleiche Version gilt als neuer")
	check(not UpdateCheck.is_newer("0.3.21", "0.3.22"), "Ältere Version gilt als neuer")
	check(UpdateCheck.can_check("0.3.22"), "Release-Build prüft nicht")
	check(not UpdateCheck.can_check("0.3"), "Editor-Build ohne Build-Nummer prüft")
	check(not UpdateCheck.can_check(""), "Leere Version prüft")


func test_update_picks_newest_release_file() -> void:
	# So liefert die GitHub-API die Releases (Zahlen als float, Reihenfolge nicht sortiert)
	var releases := [
		{"tag_name": "release-build-22", "html_url": "https://r/22", "assets": [
			{"name": "hullbound-0.3.22-debug.apk", "browser_download_url": "https://d/22.apk", "size": 100.0},
			{"name": "hullbound-0.3.22-unsigned.ipa", "browser_download_url": "https://d/22.ipa", "size": 50.0}]},
		{"tag_name": "release-build-23", "html_url": "https://r/23", "assets": [
			{"name": "hullbound-0.3.23-debug.apk", "browser_download_url": "https://d/23.apk", "size": 101.0}]},
		{"tag_name": "ipa-build-30", "html_url": "https://r/i30", "assets": [  # eigene iOS-Nummern
			{"name": "hullbound-0.3.30-unsigned.ipa", "browser_download_url": "https://d/i30.ipa", "size": 51.0}]},
		{"tag_name": "apk-build-9", "html_url": "https://r/9", "assets": [  # alter Name mit Commit
			{"name": "hullbound-9698ee6-debug.apk", "browser_download_url": "https://d/9.apk", "size": 99.0}]},
		{"tag_name": "release-build-99", "draft": true, "html_url": "https://r/99", "assets": [
			{"name": "hullbound-0.3.99-debug.apk", "browser_download_url": "https://d/99.apk", "size": 1.0}]},
		{"tag_name": "release-build-40", "html_url": "https://r/40", "assets": [  # kein HTTPS, keine Größe
			{"name": "hullbound-0.3.40-debug.apk", "browser_download_url": "http://d/40.apk", "size": 1.0},
			{"name": "hullbound-0.3.41-debug.apk", "browser_download_url": "https://d/41.apk", "size": 0.0}]},
	]
	var apk := UpdateCheck.find_update(releases, "android", "0.3.21")
	check(apk != null and apk.version == "0.3.23", "Android: 0.3.23 erwartet")
	if apk:
		check(apk.url == "https://d/23.apk" and apk.size == 101 and apk.file == "hullbound-0.3.23-debug.apk"
			and apk.page == "https://r/23", "Android: falsche Datei %s" % apk.url)
	check(UpdateCheck.find_update(releases, "android", "0.3.23") == null, "Android: Update obwohl aktuell")
	var ipa := UpdateCheck.find_update(releases, "ios", "0.3.21")
	check(ipa != null and ipa.version == "0.3.22" and ipa.page == "https://r/22", "iOS: 0.3.22 erwartet")
	check(UpdateCheck.find_update(releases, "", "0.3.1") == null, "Update für unbekannte Plattform")


func test_music_tracks_exist() -> void:
	var music := preload("res://scripts/music.gd")
	check(music.TRACKS.size() == 5, "Fünf Musikstücke")
	for track: String in music.TRACKS:
		check(ResourceLoader.exists(music.DIR + track + ".ogg"), "Musik %s fehlt" % track)
		check(music.TITLES.has(track), "Titel für %s fehlt" % track)
	for situation: String in music.AUTO:
		var track := str(music.AUTO[situation])
		check(track == "" or track in music.TRACKS, "Auto-Stück %s unbekannt" % track)


# --- Entern: Nahkampf und Türen aufbrechen ---


func test_species_melee_values() -> void:
	var dps := {}
	for sp in ["mensch", "kithra", "androide", "veyari", "ormok", "petrani"]:
		dps[sp] = CrewMember.new("X", sp, Vector2i.ZERO).melee_dps()
	check(is_equal_approx(dps.mensch, 6.0), "Mensch: 6 LP/s erwartet, %.1f" % dps.mensch)
	check(is_equal_approx(dps.kithra, 10.0) and is_equal_approx(dps.ormok, 10.0), "Kith'ra und Ormok: 10 LP/s erwartet")
	check(is_equal_approx(dps.veyari, 2.0), "Veyari: 2 LP/s erwartet, %.1f" % dps.veyari)
	check(is_equal_approx(dps.androide, 6.0) and is_equal_approx(dps.petrani, 6.0), "Androide und Petrani: 6 LP/s erwartet")


func test_crew_fights_intruder_in_room() -> void:
	var state := _quiet_state()
	var a := state.add_crew("A", "mensch", Vector2i(6, 6))
	var b := state.add_crew("B", "mensch", Vector2i(6, 7))
	var enemy := state.add_intruder("Enterer", "mensch", Vector2i(7, 6))
	_settle(state, 1.0)  # wer zur Konsole läuft, kämpft erst danach
	check(state.is_fighting(a) and state.is_fighting(enemy), "Crew und Enterer im selben Raum kämpfen nicht")
	check(a.activity == "kaempfen", "Tätigkeit beim Kampf ist '%s'" % a.activity)
	_settle(state, 10.0)
	check(state.intruders.is_empty(), "Zwei gegen einen: Enterer lebt nach 10 s noch (%.0f LP)" % enemy.hp)
	check(state.crew.size() == 2, "Crew ist gefallen")
	check(a.hp < a.max_hp or b.hp < b.max_hp, "Enterer hat nicht zurückgeschlagen")
	check(not state.is_fighting(a), "Kampf endet nicht nach dem Sieg")


func test_intruder_attacks_weakest_and_kills_alone_crew() -> void:
	var state := _quiet_state()
	var strong := state.add_crew("Stark", "ormok", Vector2i(6, 6))
	var weak := state.add_crew("Schwach", "veyari", Vector2i(6, 7))
	state.add_intruder("Enterer", "ormok", Vector2i(7, 6))
	_settle(state, 2.0)
	check(weak.hp < weak.max_hp and is_equal_approx(strong.hp, strong.max_hp), "Enterer greift nicht den mit den wenigsten LP an")


func test_fighting_crew_neither_repairs_nor_mans_console() -> void:
	var state := _quiet_state()
	var waffen := state.layout.room_index_by_id("waffen")
	state.get_system("waffen").apply_damage(1)
	var gunner := state.add_crew("Schütze", "mensch", Vector2i(6, 6))
	_settle(state, 1.0)
	var console: Variant = state.layout.console_of(waffen)
	if console != null:
		check(state.operator_of(waffen) == gunner, "Schütze sitzt nicht an der Konsole")
	var progress := state.get_system("waffen").repair_progress
	state.add_intruder("Enterer", "petrani", Vector2i(7, 7))
	_settle(state, 2.0)
	check(state.operator_of(waffen) == null, "Wer kämpft, bedient trotzdem die Konsole")
	check(state.get_system("waffen").damage == 1 and state.get_system("waffen").repair_progress <= progress + 0.001, "Wer kämpft, repariert trotzdem")


func test_intruder_breaks_closed_door() -> void:
	var state := _quiet_state()
	var target := state.layout.room_index_by_id("erweiterung_1")
	var enemy := state.add_intruder("Enterer", "mensch", Vector2i(1, 1))
	check(not state.is_door_open(Vector2i(1, 1), Vector2i(2, 1)), "Tür ist nicht zu")
	check(state.move_intruder(enemy, target), "Enterer findet keinen Weg")
	_settle(state, 3.0)
	check(enemy.tile == Vector2i(1, 1) and enemy.activity == "aufbrechen", "Enterer geht durch die geschlossene Tür (Kachel %s, '%s')" % [enemy.tile, enemy.activity])
	_settle(state, 1.5)
	check(state.is_door_open(Vector2i(1, 1), Vector2i(2, 1)), "Tür nach %.0f s nicht aufgebrochen" % ShipState.DOOR_BREAK_TIME)
	check(state.events.any(func(e: Dictionary) -> bool: return e.type == "door_broken"), "Kein Ereignis door_broken")
	var arrived := false
	for i in 30:
		state.update(0.1)
		arrived = arrived or state.layout.room_index_at(enemy.tile) == target
	check(arrived, "Enterer kommt nach dem Aufbrechen nicht an")


func test_open_door_does_not_stop_intruder() -> void:
	var state := _quiet_state()
	state.set_door_open(Vector2i(1, 1), Vector2i(2, 1), true)
	var enemy := state.add_intruder("Enterer", "mensch", Vector2i(1, 1))
	state.move_intruder(enemy, state.layout.room_index_by_id("erweiterung_1"))
	_settle(state, 1.5)
	check(state.layout.room_index_at(enemy.tile) == state.layout.room_index_by_id("erweiterung_1"), "Offene Tür bremst den Enterer")


func test_medbay_does_not_heal_intruders_but_fire_hurts_them() -> void:
	var state := _quiet_state()
	var medbay := state.layout.room_index_by_id("medbay")
	while state.add_power("medbay"):
		pass
	var tile: Vector2i = state.layout.room_tiles(medbay)[0]
	var enemy := state.add_intruder("Enterer", "mensch", tile)
	enemy.hp = 50.0
	_settle(state, 3.0)
	check(is_equal_approx(enemy.hp, 50.0), "Medbay heilt Enterer (%.0f LP)" % enemy.hp)
	state.start_fire(tile)
	_settle(state, 1.0)
	check(enemy.hp < 50.0, "Feuer verletzt Enterer nicht")


## Fehler: Im Kampf war trotz geladenem Antrieb und Pilot kein Fluchtziel erreichbar.
func test_flight_target_reachable_during_battle() -> void:
	var run := RunState.new(3)
	run.current = run.map.boss_id()
	check(run.needs_battle(), "Boss wartet nicht")
	var target: int = run.node().links[0]
	check(not run.can_jump_to(target), "Ohne Kampf-Flucht darf der Sprung am Kampfknoten nicht gehen")
	check(run.can_jump_to(target, true), "Fluchtziel im Kampf nicht erreichbar")


## Fehler: Jäger hinter der Front an einem Kampfknoten besiegt, danach wartete der alte Gegner
## weiter (needs_battle), ohne dass ein Kampf begann: Kein Sprung und kein Notsignal möglich.
func test_hunter_win_on_battle_node_does_not_block() -> void:
	var run := RunState.new(3)
	var target: int = run.node().links[0]
	run.map.node(target).type = "kampf"
	run.front = 5.0  # alles hinter der Front
	check(run.jump_to(target) and run.hunter_battle, "Jäger greifen nicht an")
	run.finish_battle("sieg")
	check(not run.needs_battle(), "Nach dem Sieg über die Jäger wartet noch ein Kampf")
	check(run.can_jump_to(run.node().links[0]), "Nach dem Sieg über die Jäger kein Sprung möglich")


## Fehler: Kampf am geschafften Ausgang (z. B. Piraten nach dem Notsignal). Fluchtziele auf der alten
## Karte gibt es nicht mehr, der Sektorsprung verlangte „kein Kampf“: Flucht war unmöglich.
func test_flight_from_battle_at_cleared_exit_leaves_sector() -> void:
	var run := RunState.new(3)
	run.current = run.map.boss_id()
	run.finish_battle("sieg")
	check(run.sector_cleared, "Boss-Sieg schafft den Sektor nicht")
	run.pending_battle[run.current] = {}
	check(run.needs_battle(), "Kampf nach dem Notsignal wartet nicht")
	check(not run.can_leave_sector(), "Sektorsprung ohne Flucht trotz Kampf möglich")
	check(run.can_leave_sector(true), "Flucht aus dem Kampf am geschafften Ausgang unmöglich")
	run.finish_battle("entkommen")
	var sector := run.sector
	check(run.leave_sector() and run.sector == sector + 1, "Nach der Flucht kein Sektorsprung")
	check(not run.fleeing, "Fluchtzustand bleibt im neuen Sektor hängen")


## Fehler: Notsignal am geschafften Boss-Ausgang, die Piraten antworten. Gebaut wurde der Gegner nach
## dem Knotentyp, also kam noch einmal das Boss-Flaggschiff statt eines Piratenkutters.
func test_distress_battle_at_boss_exit_is_no_boss() -> void:
	var run := RunState.new(3)
	run.current = run.map.boss_id()
	var boss_name := run.create_enemy().layout.display_name
	run.finish_battle("sieg")
	run.fuel = 0
	check(run.can_send_distress(), "Kein Notsignal am geschafften Ausgang ohne Treibstoff")
	run.pending_battle[run.current] = {"fuel": 3}  # wie „Piraten antworten“
	check(run.needs_battle() and not run.is_boss_battle(), "Notsignal-Kampf gilt als Bosskampf")
	check(run.create_enemy().layout.display_name != boss_name, "Notsignal-Kampf am Ausgang bringt den Boss zurück")


# --- Entern Schritte 2–5 ---


## Plünderer mit Teleporter und `party` Enterern (wie RunState.create_enemy ab Stufe 6).
func _boarding_enemy(party := 2, waves := 1, self_destruct := false) -> ShipState:
	var layout := ShipLayout.load_json("res://data/ships/pluenderer.json")
	var enemy := ShipState.new(layout)
	enemy.fire_chance = 0.0
	enemy.breach_chance = 0.0
	for system in ["cockpit", "waffen", "schilde"]:
		enemy.add_crew("G-" + system, "mensch", layout.console_of(layout.room_index_by_id(system)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	RunState.equip_boarding(enemy, {"party": party, "waves": waves, "self_destruct": self_destruct}, [["mensch", 1]], rng, {})
	while enemy.remove_power("waffen"):
		pass  # Gegner schießt nicht, damit nur das Entern zählt
	return enemy


func _crewed_player() -> ShipState:
	var state := _quiet_state()
	state.add_crew("Mara", "mensch", state.layout.console_of(state.layout.room_index_by_id("cockpit")))
	return state


func test_boarders_beam_back_after_partial_success() -> void:
	var player := _crewed_player()
	var enemy := _boarding_enemy(2, 2)
	var battle := Battle.new(player, enemy, 5)
	var events: Array[Dictionary] = []
	var boarded_at := -1
	var spare_on_board := 0
	for i in 1200:
		battle.update(0.1)
		events.append_array(battle.take_events())
		if boarded_at < 0 and not player.intruders.is_empty():
			boarded_at = player.intruder_sabotage
			spare_on_board = battle.boarding.spare_boarders().size()
		if events.any(func(e: Dictionary) -> bool: return e.type == "boarders_returned"):
			break
	check(boarded_at >= 0, "Kein Enterkommando an Bord")
	var back := events.filter(func(e: Dictionary) -> bool: return e.type == "boarders_returned")
	check(not back.is_empty(), "Enterer beamen nach dem Teilerfolg nicht zurück")
	check(player.intruder_sabotage - boarded_at >= Boarding.RETURN_AFTER_SABOTAGE, "Zurückgebeamt vor dem Teilerfolg")
	check(player.intruders.is_empty(), "Nach dem Zurückbeamen noch Enterer an Bord")
	check(not back.is_empty() and battle.boarding.spare_boarders().size() == spare_on_board + int(back[0].count), "Zurückgekehrte stehen nicht wieder bereit")
	# zweite Welle darf kommen, nachdem der Teleporter neu geladen hat
	for i in 400:
		battle.update(0.1)
		if not player.intruders.is_empty():
			break
	check(not player.intruders.is_empty() and battle.boarding.waves_sent == 2, "Keine zweite Welle nach der Rückkehr")


func test_boarders_stay_without_enemy_teleporter() -> void:
	var player := _quiet_state()  # ohne Crew: die Enterer überleben und sabotieren in Ruhe
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 5)
	for i in 400:
		battle.update(0.1)
		if not player.intruders.is_empty():
			break
	enemy.get_system("teleporter").apply_damage(1)
	for i in 600:
		battle.update(0.1)
	check(player.intruder_sabotage >= Boarding.RETURN_AFTER_SABOTAGE and not player.intruders.is_empty(), \
		"Enterer beamen ohne heilen Teleporter zurück")


func test_pluenderer_layout_with_teleporter_room_is_valid() -> void:
	for path in ["res://data/ships/pluenderer.json", "res://data/ships/piraten_kutter_schwer.json"]:
		var layout := ShipLayout.load_json(path)
		check(layout.validate().is_empty(), "%s: %s" % [path, ", ".join(layout.validate())])
		check(layout.room_index_by_id("teleporter") >= 0, "%s ohne Teleporterraum" % path)


func test_enemy_boarding_warns_then_beams_party() -> void:
	var player := _crewed_player()
	var enemy := _boarding_enemy(2)
	check(enemy.crew.size() == 5 and enemy.boarders.size() == 2, "Gegner hat nicht 3 + 2 Leute")
	var battle := Battle.new(player, enemy, 3)
	var warned := -1
	var boarded := false
	var warn_time := 0.0
	var board_time := 0.0
	for i in 400:
		battle.update(0.1)
		for e in battle.take_events():
			if e.type == "boarding_warning":
				warned = e.room
				warn_time = i * 0.1
			elif e.type == "boarded":
				boarded = true
				board_time = i * 0.1
		if boarded:
			break
	check(warned >= 0, "Keine Vorwarnung vor dem Enterkommando")
	check(boarded and player.intruders.size() == 2, "Enterkommando nicht an Bord (%d)" % player.intruders.size())
	check(board_time - warn_time >= Boarding.WARNING_TIME - 0.15, "Vorwarnung kürzer als %.0f s" % Boarding.WARNING_TIME)
	check(enemy.crew.size() == 3, "Enterer noch in der Gegner-Crew")
	check(player.layout.room_index_at(player.intruders[0].tile) == warned, "Enterer nicht im gewarnten Raum")


func test_intruders_sabotage_empty_system_room_and_move_on() -> void:
	var state := _quiet_state()
	var waffen := state.layout.room_index_by_id("waffen")
	var sys := state.get_system("waffen")
	var enemy := state.add_intruder("Enterer", "mensch", state.layout.room_tiles(waffen)[0])
	_settle(state, ShipState.SABOTAGE_TIME + 0.2)
	check(sys.damage == 1, "Kein Systemschaden nach %.0f s (%d)" % [ShipState.SABOTAGE_TIME, sys.damage])
	check(state.events.any(func(e: Dictionary) -> bool: return e.type == "sabotage"), "Kein Ereignis sabotage")
	_settle(state, ShipState.SABOTAGE_TIME * sys.capacity)
	check(sys.usable() == 0, "Waffen nicht ganz zerstört")
	_settle(state, 3.0)
	check(state.layout.room_index_at(enemy.current_tile()) != waffen or enemy.is_moving(), "Enterer zieht nicht weiter")


func test_easy_slows_sabotage_and_boss_boarding() -> void:
	var state := _quiet_state()
	state.sabotage_time_factor = 2.0
	var waffen := state.layout.room_index_by_id("waffen")
	state.add_intruder("Enterer", "mensch", state.layout.room_tiles(waffen)[0])
	_settle(state, ShipState.SABOTAGE_TIME + 0.2)
	check(state.get_system("waffen").damage == 0, "Sabotage auf Leicht nicht langsamer")
	_settle(state, ShipState.SABOTAGE_TIME)
	check(state.get_system("waffen").damage == 1, "Sabotage auf Leicht bleibt ganz aus")
	var easy := RunState.new(7, RunState.MODE_HUNT, Loadout.default_config("frachter", "leicht"))
	var normal := RunState.new(7, RunState.MODE_HUNT, Loadout.default_config("frachter", "normal"))
	check(is_equal_approx(easy.sabotage_time_factor(), 2.0) and is_equal_approx(normal.sabotage_time_factor(), 1.3333), "Sabotage-Faktor je Schwierigkeit falsch")
	for r: RunState in [easy, normal]:
		r.sector = 2
	check(int(easy._boarding_spec("boss_schleier", 0, true, false).waves) == 1, "Leicht: Boss entert mit mehr als einer Welle")
	check(int(normal._boarding_spec("boss_schleier", 0, true, false).waves) == 2, "Normal: Boss-Enterwellen verändert")


func test_crew_death_cause_lands_in_run_log() -> void:
	var run := RunState.new(9)
	run.run_log.begin(run, "sprung", run.current)
	var victim: CrewMember = run.ship.crew[0]
	var room := run.ship.layout.room_index_at(victim.current_tile())
	for i in 20:
		if not run.ship.crew.has(victim):
			break
		run.ship.take_hit(room, 3)
	check(not run.ship.crew.has(victim), "Crew überlebt Dauerbeschuss")
	run.run_log.close(run)
	var e: Dictionary = run.run_log.entries.back()
	check(str(e.get("crew_causes", {}).get(victim.display_name, "")) == "treffer", "Todesursache fehlt: %s" % str(e.get("crew_causes")))
	check(run.ship.death_causes.is_empty(), "Todesursachen nach dem Abschluss nicht geleert")
	check(" · ".join(run.run_log.biggest_losses(3)).contains("Treffer"), "Ende-Banner nennt die Ursache nicht")


func test_defender_in_room_stops_sabotage() -> void:
	var state := _quiet_state()
	var waffen := state.layout.room_index_by_id("waffen")
	var tiles := state.layout.room_tiles(waffen)
	state.add_crew("Ormok", "ormok", tiles[1])
	state.add_intruder("Enterer", "veyari", tiles[0])
	_settle(state, 6.0)
	check(state.get_system("waffen").damage == 0, "Enterer sabotiert trotz Verteidiger im Raum")


func test_enemy_teleporter_damage_stops_boarding() -> void:
	var player := _crewed_player()
	var enemy := _boarding_enemy(2)
	enemy.get_system("teleporter").apply_damage(1)
	var battle := Battle.new(player, enemy, 4)
	for i in 400:
		battle.update(0.1)
	check(player.intruders.is_empty(), "Enterkommando trotz zerstörtem Teleporter")


func test_intruders_surrender_when_battle_ends() -> void:
	var player := _crewed_player()
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 3)
	for i in 400:
		battle.update(0.1)
		if not player.intruders.is_empty():
			break
	check(not player.intruders.is_empty(), "Kein Enterkommando")
	enemy.hull = 0
	battle.update(0.1)
	check(battle.outcome == "sieg", "Zerstörter Gegner ist kein Sieg")
	check(player.intruders.is_empty(), "Enterer bleiben nach dem Kampf an Bord")
	player.end_combat()
	check(player.intruders.is_empty() and player.bots.is_empty(), "Nach dem Kampf noch Enterer oder Bots")


func _player_with_teleporter(level := 1) -> ShipState:
	var state := _crewed_player()
	check(state.install_module("teleporter", level), "Teleporter lässt sich nicht einbauen")
	state.get_system("reaktor").capacity = 12
	state.add_power("teleporter")
	var room := state.layout.room_of_system("teleporter")
	var tiles := state.layout.room_tiles(room)
	state.add_crew("Krr'ith", "kithra", tiles[0])
	state.add_crew("Brakka", "ormok", tiles[1])
	state.add_crew("Tess", "mensch", tiles[2])
	return state


func test_teleporter_beams_crew_over_and_back() -> void:
	var player := _player_with_teleporter(1)
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 5)
	check(battle.boarding.level() == 1 and battle.boarding.capacity() == 2, "Teleporter Stufe 1 hat nicht 2 Plätze")
	var target := enemy.layout.room_index_by_id("antrieb")
	check(battle.beam_over(target) == 2, "Stufe 1 beamt nicht genau 2 Leute")
	check(player.away.size() == 2 and enemy.intruders.size() == 2, "Außenteam nicht drüben")
	check(player.crew.size() == 2, "Außenteam noch in der Crew an Bord")
	check(not player.is_crew_dead(), "Schiff gilt als verlassen, obwohl Leute drüben sind")
	check(battle.beam_back() == 0, "Zurückbeamen ohne Ladung möglich")
	for i in int(Boarding.CHARGE_TIME[1] * 10) + 5:
		battle.update(0.1)
		if battle.outcome != "":
			break
	var alive := player.away.size()
	check(battle.beam_back() == alive and player.away.is_empty(), "Zurückbeamen holt nicht alle")
	check(player.crew.size() == 2 + alive, "Zurückgebeamte fehlen in der Crew")


func test_teleporter_level_sets_capacity_and_charge() -> void:
	check(Boarding.CAPACITY[2] == 3 and Boarding.CAPACITY[3] == 4, "Kapazität 3/4 falsch")
	check(Boarding.CHARGE_TIME[1] > Boarding.CHARGE_TIME[2] and Boarding.CHARGE_TIME[2] > Boarding.CHARGE_TIME[3], "Mehr Energie lädt nicht schneller")


func test_teleporter_power_shortens_charge_bars_set_capacity() -> void:
	var player := _player_with_teleporter(3)
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 5)
	var b := battle.boarding
	check(b.level() == 1 and b.capacity() == 4, "3 Balken mit 1 Energie: Kapazität nach Balken erwartet (%d/%d)" % [b.level(), b.capacity()])
	var slow := b.charge_time()
	player.add_power("teleporter")
	player.add_power("teleporter")
	check(b.level() == 3 and b.charge_time() < slow, "Mehr Energie verkürzt die Ladezeit nicht")
	b.charge = 0.0
	battle.update(Boarding.CHARGE_TIME[3] + 0.1)
	check(b.ready(), "Mit voller Energie nach %.0f s nicht geladen" % Boarding.CHARGE_TIME[3])
	player.get_system("teleporter").damage = 2
	player._rebalance()
	check(b.capacity() == 2, "Beschädigte Balken senken die Kapazität nicht")


func test_teleporter_beams_only_picked_crew() -> void:
	var player := _player_with_teleporter(2)
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 5)
	var there := player.crew_in_teleporter()
	check(there.size() == 3, "3 Leute im Teleporterraum erwartet")
	check(battle.boarding.beam_party().size() == 3, "Ohne Auswahl kommen nicht alle mit")
	var pick: Array = [there[1]]
	check(battle.beam_over(enemy.layout.room_index_by_id("antrieb"), pick) == 1, "Nicht genau die gewählte Person gebeamt")
	check(player.away.size() == 1 and player.away[0] == there[1], "Falsche Person drüben")
	check(player.crew.has(there[0]) and player.crew.has(there[2]), "Nicht gewählte Leute sind mitgebeamt")


func test_away_team_follows_orders_and_stays() -> void:
	var player := _player_with_teleporter(1)
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 5)
	battle.beam_over(enemy.layout.room_index_by_id("antrieb"))
	var member: CrewMember = player.away[0]
	var target := enemy.layout.room_index_by_id("teleporter")
	check(battle.order_away(member, target), "Befehl an das Außenteam abgelehnt")
	check(enemy.held_room(member) == target, "Zielraum nicht gemerkt")
	for i in 400:
		battle.update(0.1)
		if battle.outcome != "" or not player.away.has(member):
			break
	if player.away.has(member):
		check(enemy.layout.room_index_at(member.tile) == target, "Außenteam ist nicht im befohlenen Raum geblieben")
		check(enemy.get_system("teleporter").usable() == 0, "Außenteam sabotiert den befohlenen Raum nicht")
	check(not battle.order_away(player.crew[0], target), "Befehl an jemanden an Bord angenommen")


func test_away_team_dies_with_destroyed_enemy() -> void:
	var player := _player_with_teleporter(1)
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 6)
	battle.beam_over(enemy.layout.room_index_by_id("antrieb"))
	enemy.hull = 0
	battle.update(0.1)
	var lost := battle.take_events().filter(func(e: Dictionary) -> bool: return e.type == "away_lost")
	check(battle.outcome == "sieg" and player.away.is_empty(), "Außenteam überlebt die Zerstörung")
	check(not lost.is_empty() and (lost[0].names as Array).size() == 2, "Keine Meldung über verlorene Leute")
	check(player.crew.size() == 2, "Verlorene Leute wieder an Bord")


func test_capture_when_enemy_crew_dies() -> void:
	var player := _crewed_player()
	var enemy := _boarding_enemy(2)
	var battle := Battle.new(player, enemy, 8)
	for member: CrewMember in enemy.crew.duplicate():
		enemy.hurt(member, 1000.0)
	battle.update(0.1)
	check(battle.outcome == "gekapert", "Tote Gegner-Crew ist keine Kaperung: '%s'" % battle.outcome)


func test_hunter_and_boss_self_destruct_after_capture() -> void:
	var player := _player_with_teleporter(1)
	var enemy := _boarding_enemy(2, 0, true)
	var battle := Battle.new(player, enemy, 9)
	battle.beam_over(enemy.layout.room_index_by_id("antrieb"))
	for member: CrewMember in enemy.crew.duplicate():
		enemy.hurt(member, 1000.0)
	battle.update(0.1)
	check(battle.outcome == "" and battle.boarding.self_destruct > 0.0, "Keine Selbstzerstörung nach Kaperung")
	for i in int(Boarding.SELF_DESTRUCT_TIME * 10) + 5:
		battle.update(0.1)
		if battle.outcome != "":
			break
	check(battle.outcome == "sieg" and enemy.is_destroyed(), "Selbstzerstörung zerstört das Schiff nicht")
	check(player.away.is_empty(), "Außenteam überlebt die Selbstzerstörung")


func test_capture_gives_more_loot_and_fuel() -> void:
	var a := RunState.new(77)
	var b := RunState.new(77)
	for run: RunState in [a, b]:
		run.jump_to(run.node().links[0])
		run.pending_battle[run.current] = {}
	var fuel_a := a.fuel
	a.finish_battle("sieg")
	b.finish_battle("gekapert", [])
	check(b.scrap > a.scrap, "Kaperung bringt nicht mehr Rohstoffe (%d vs %d)" % [b.scrap, a.scrap])
	check(b.fuel >= fuel_a + 2, "Kaperung bringt keinen Treibstoff")
	var c := RunState.new(5)
	c.jump_to(c.node().links[0])
	c.pending_battle[c.current] = {}
	c.rules["capture"] = {"scrap_factor": 1.5, "fuel": 2, "weapon_chance": 1.0}
	var weapons := c.ship.all_weapon_ids().size()
	c.finish_battle("gekapert", ["torpedo"])
	check(c.ship.all_weapon_ids().has("torpedo") or c.last_reward.contains("verkauft"), "Keine Waffe des Gegners erbeutet (%d -> %d)" % [weapons, c.ship.all_weapon_ids().size()])


func test_boarding_rules_by_stage() -> void:
	var run := RunState.new(11)
	check(run._boarding_spec("pluenderer", 5, false, false).is_empty(), "Plünderer entert schon vor Stufe 6")
	check(int(run._boarding_spec("pluenderer", 6, false, false).get("party", 0)) == 2, "Plünderer entert ab Stufe 6 nicht mit 2")
	check(run._boarding_spec("piraten_kutter_schwer", 9, false, false).is_empty(), "Schwerer Kutter entert vor Stufe 10")
	check(not run._boarding_spec("piraten_kutter_schwer", 10, false, false).is_empty(), "Schwerer Kutter entert ab 10 nicht")
	check(run._boarding_spec("piraten_kutter", 20, false, false).is_empty(), "Kleiner Kutter entert")
	check(int(run._boarding_spec("", 0, true, false).get("waves", 0)) == 0, "Boss entert schon in Sektor 1")
	check(run._boarding_spec("", 0, true, false).get("self_destruct", false), "Boss ohne Selbstzerstörung")
	run.sector = 2
	check(int(run._boarding_spec("", 0, true, false).get("waves", 0)) > 0, "Boss entert ab Sektor 2 nicht")
	check(run._boarding_spec("", 0, false, true).get("self_destruct", false), "Jäger ohne Selbstzerstörung")


func test_enemy_crew_has_names_and_species() -> void:
	var run := RunState.new(31)
	var enemy := run.create_enemy(run.node().links[0])
	var names := {}
	for member in enemy.crew:
		check(not (member.display_name in ["Kapitänin", "Schütze", "Mechaniker"]), "Gegner heißt noch %s" % member.display_name)
		check(Species.known(member.species), "Unbekannte Spezies %s" % member.species)
		names[member.display_name] = true
	check(names.size() == enemy.crew.size(), "Doppelte Namen in der Gegner-Crew")


func test_teleporter_needs_sector_reactor_and_free_room() -> void:
	var run := RunState.new(12)
	check(run.module_problem("teleporter") != "", "Teleporter ohne Reaktor 10 einbaubar")
	run.ship.get_system("reaktor").capacity = 10
	check(run.module_problem("teleporter") == "", "Teleporter mit Reaktor 10 nicht einbaubar: %s" % run.module_problem("teleporter"))
	run._stock_modules({})
	var stock := {}
	run._stock_modules(stock)
	check(not (stock.modules as Array).has("teleporter"), "Teleporter in Sektor 1 im Angebot")
	run.sector = 2
	var seen := false
	for node_id in 30:
		var s := {}
		run.current = node_id % run.map.nodes.size()
		run._stock_modules(s)
		seen = seen or (s.modules as Array).has("teleporter")
	check(seen, "Teleporter ab Sektor 2 nie im Angebot")


func test_droid_bay_bots_fight_intruders() -> void:
	var state := _quiet_state()
	check(state.install_module("droiden", 2), "Droiden-Bay lässt sich nicht einbauen")
	state.get_system("reaktor").capacity = 12
	state.add_power("droiden")
	state.add_power("droiden")
	var waffen := state.layout.room_index_by_id("waffen")
	var enemy := state.add_intruder("Enterer", "mensch", state.layout.room_tiles(waffen)[0])
	_settle(state, 1.0)
	check(state.bots.size() == 2, "Nicht 2 Abwehrbots unterwegs (%d)" % state.bots.size())
	_settle(state, 30.0)
	check(not state.intruders.has(enemy), "Abwehrbots besiegen den Enterer nicht")


func _droid_ship(power := 2) -> ShipState:
	var state := _quiet_state()
	check(state.install_module("droiden", 2), "Droiden-Bay lässt sich nicht einbauen")
	state.get_system("reaktor").capacity = 12
	for i in power:
		state.add_power("droiden")
	return state


func test_repair_bots_fix_damage_without_crew() -> void:
	var state := _droid_ship(2)
	state.in_combat = false
	state.get_system("schilde").damage = 2
	var waffen := state.layout.room_index_by_id("waffen")
	var fire_tile: Vector2i = state.layout.room_tiles(waffen)[0]
	state.start_fire(fire_tile)
	_settle(state, 1.0)
	check(state.bots.size() == 2, "Außerhalb des Kampfs keine Reparaturbots (%d)" % state.bots.size())
	_settle(state, 60.0)
	check(state.get_system("schilde").damage == 0, "Reparaturbots reparieren die Schilde nicht")
	check(not state.fires.has(fire_tile) and state.fires_in_room(waffen).is_empty(), "Reparaturbots löschen das Feuer nicht")
	_settle(state, 10.0)
	var bay := state.layout.room_of_system("droiden")
	for bot in state.bots:
		check(state.layout.room_index_at(bot.destination()) == bay, "Bot kehrt ohne Arbeit nicht in die Bay zurück")


func test_repair_bots_are_slower_than_crew_and_fight_first() -> void:
	check(ShipState.BOT_REPAIR < 1.0, "Bots sollen langsamer arbeiten als Crew")
	var state := _droid_ship(1)
	state.get_system("schilde").damage = 2
	var waffen := state.layout.room_index_by_id("waffen")
	var enemy := state.add_intruder("Enterer", "mensch", state.layout.room_tiles(waffen)[0])
	_settle(state, 3.0)
	check(state.bots.size() == 1, "Kein Bot unterwegs")
	check(state.layout.room_index_at(state.bots[0].destination()) == waffen, "Bot läuft bei Enterern nicht zum Kampf")
	_settle(state, 40.0)
	check(not state.intruders.has(enemy), "Bot besiegt den Enterer nicht")


func test_modules_survive_save_and_load() -> void:
	_save_paths()
	var run := _played_run()
	run.ship.install_module("teleporter", 2)
	run.ship.install_module("droiden", 1)
	run.ship.bot_stock = 1
	var tele_room := run.ship.module_room_id("teleporter")
	check(SaveGame.save(run), "Speichern fehlgeschlagen")
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.ship.module_room_id("teleporter") == tele_room, "Teleporter nach dem Laden weg oder woanders")
	if loaded:
		check(loaded.ship.get_system("teleporter").capacity == 2, "Teleporterstufe falsch")
		check(loaded.ship.systems.has("droiden") and loaded.ship.bot_stock == 1, "Droiden-Bay oder Bots falsch")
	SaveGame.clear()



# --- Run-Protokoll und Kleinentscheidungen ---


func test_run_log_records_station_deltas() -> void:
	var run := RunState.new(21)
	check(run.run_log.entries.size() == 1 and run.run_log.entries[0].kind == "start", "Protokoll beginnt nicht mit dem Start")
	var next: int = run.node().links[0]
	run.map.node(next).type = "leer"
	run.jump_to(next)
	run.ship.hull -= 5
	run.scrap += 7
	var lost: CrewMember = run.ship.crew.back()
	run.ship.crew.erase(lost)
	var after: int = run.node().links[0]
	run.map.node(after).type = "leer"
	run.jump_to(after)
	check(run.run_log.entries.size() == 3, "Je Sprung ein Eintrag erwartet, %d gefunden" % run.run_log.entries.size())
	var e: Dictionary = run.run_log.entries[1]
	check(e.kind == "sprung" and e.node == next and e.type == "leer", "Sprungeintrag ohne Ziel")
	check(e.fuel <= 0, "Treibstoff des Sprungs fehlt: %d" % e.fuel)
	check(e.hull == -5 and e.scrap == 7, "Hülle/Rohstoffe falsch: %d / %d" % [e.hull, e.scrap])
	check((e.crew_lost as Array).has(lost.display_name), "Crew-Verlust fehlt")
	var losses := run.run_log.biggest_losses(3)
	check(losses.size() == 2 and losses[0].contains(lost.display_name), "Auswertung falsch: %s" % [losses])


func test_run_log_notes_events_and_battles() -> void:
	var run := RunState.new(3)
	run.current = run.map.boss_id()
	run.create_enemy()
	run.finish_battle("sieg")
	var battles: Array = run.run_log.entries.back().battles
	check(battles.size() == 1 and battles[0].kind == "boss" and battles[0].outcome == "sieg" \
		and str(battles[0].enemy) != "", "Bosskampf nicht protokolliert: %s" % [battles])
	var ev := _event_run("wrack_frachter")
	check((ev.run_log.entries.back().events as Array).has("wrack_frachter"), "Ereignis nicht protokolliert")


func test_run_log_saved_with_run_and_written_on_end() -> void:
	_save_paths()
	var run := _played_run()
	run.run_log.play_time = 42.0
	check(SaveGame.save(run), "Speichern scheitert")
	var loaded := SaveGame.load_run()
	check(loaded != null and loaded.run_log.entries.size() == run.run_log.entries.size() \
		and is_equal_approx(loaded.run_log.play_time, 42.0) and not loaded.run_log.partial, "Protokoll nicht im Spielstand")
	loaded.ship.hull = 0
	loaded.result = "verloren"
	RunLog.dir = "user://test_runlogs"
	DirAccess.make_dir_recursive_absolute(RunLog.dir)
	for f in DirAccess.get_files_at(RunLog.dir):
		DirAccess.remove_absolute(RunLog.dir.path_join(f))
	var file := loaded.finish_log()
	check(file != "" and FileAccess.file_exists(file), "Protokoll nicht geschrieben")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	check(data is Dictionary and data.result == "verloren" and str(data.cause).begins_with("Hülle zerstört") \
		and (data.entries as Array).size() == run.run_log.entries.size(), "Protokolldatei unvollständig")
	check(loaded.finish_log() == file, "Protokoll doppelt geschrieben")
	for i in RunLog.KEEP + 3:
		var extra := FileAccess.open(RunLog.dir.path_join("run-2000-01-01T00-00-%02d.json" % i), FileAccess.WRITE)
		extra.store_string("{}")
		extra.close()
	RunLog.prune()
	var left := DirAccess.get_files_at(RunLog.dir)
	check(left.size() == RunLog.KEEP and Array(left).has(file.get_file()), "Aufräumen behält nicht die neuesten %d" % RunLog.KEEP)
	for f in left:
		DirAccess.remove_absolute(RunLog.dir.path_join(f))
	RunLog.dir = RunLog.DIR
	SaveGame.clear()


func test_old_save_gets_partial_run_log() -> void:
	var run := _played_run()
	var data := SaveGame.to_dict(run)
	data.version = 7
	(data.run as Dictionary).erase("log")
	var loaded := SaveGame.from_dict(SaveGame._migrate(data))
	check(loaded != null and loaded.run_log.partial and loaded.run_log.entries.size() == 1, "Alter Stand ohne Teilprotokoll")


func test_distress_costs_front_step_in_hunt() -> void:
	var run := RunState.new(21)
	var next: int = run.node().links[0]
	run.map.node(next).type = "leer"
	run.jump_to(next)
	run.fuel = 0
	var front := run.front
	check(run.send_distress() and is_equal_approx(run.front, front + run.front_step()), "Notsignal kostet keinen Frontschritt")
	var endless := RunState.new(21, RunState.MODE_ENDLESS)
	endless.fuel = 0
	front = endless.front
	check(endless.send_distress() and endless.front == front, "Notsignal im Endlos-Modus verschiebt die Front")
	var late := RunState.new(21)  # hinter der Front antworten die Jäger
	late.fuel = 0
	late.front = 5.0
	check(late.send_distress() and late.hunter_battle and late.dialog.is_empty() and late.needs_battle(), \
		"Notsignal hinter der Front bringt keine Jäger")


func test_last_weapon_stays_installed() -> void:
	var ship := RunState.create_player_ship()
	while ship.weapons.size() > 1:
		check(ship.store_weapon(0), "Ausbau ins Lager klappt nicht")
	check(ship.weapons.size() == 1 and not ship.store_weapon(0), "Letzte Waffe lässt sich einlagern")


func test_last_fuel_trade_is_marked() -> void:
	var run := RunState.new(12)
	run.ship.hull -= 10
	run.fuel = 1
	var trade: Array = run.shop_supplies().filter(func(o: Dictionary) -> bool: return o.cost.has("fuel"))
	check(trade.size() == 1 and trade[0].get("last_fuel", false) and str(trade[0].text).contains("letzter Treibstoff"), "Tausch des letzten Treibstoffs ohne Warnung")
	check(trade[0].enabled, "Tausch des letzten Treibstoffs gesperrt")
	run.fuel = 5
	trade = run.shop_supplies().filter(func(o: Dictionary) -> bool: return o.cost.has("fuel"))
	check(not trade[0].get("last_fuel", false), "Warnung trotz genug Treibstoff")
	run.fuel = 1
	var repair: Array = run._repair_offers().filter(func(o: Dictionary) -> bool: return o.cost.has("fuel"))
	check(repair.size() == 1 and repair[0].get("last_fuel", false), "Reparaturstation warnt nicht vor dem letzten Treibstoff")

# --- Prolog und Planetenkarte ---


func _prolog_planet() -> PlanetState:
	var p := PlanetState.load_json("res://data/planets/keth4.json")
	p.protected = true
	for n in ["Mara Voss", "Jonas Reil", "Ilka Brandt"]:
		p.add_crew(CrewMember.new(n, "mensch", Vector2i.ZERO))
	return p


## Lässt die Zeit laufen, bis `done` wahr ist (höchstens `limit` Sekunden). Wahr bei Erfolg.
func _run_planet(p: PlanetState, done: Callable, limit := 60.0) -> bool:
	var t := 0.0
	while t < limit:
		p.update(0.1)
		t += 0.1
		if done.call():
			return true
	return false


func test_prolog_map_is_valid() -> void:
	var p := _prolog_planet()
	check(p.validate().is_empty(), "Prolog-Karte: %s" % ", ".join(p.validate()))
	check(p.size == Vector2i(26, 12), "Prolog-Karte hat %s Kacheln" % p.size)
	check(p.starts.size() == 3 and not p.ship_tiles.is_empty() and p.targets.has("person"), "Start, Landeplatz oder Ssael fehlt")
	check(p.fires.size() == 1 and p.doors.size() == 1 and p.breaches.size() == 1 and p.medkits.size() == 1, "Brand, Luke, Leck oder Medkit fehlt")
	check(p.pickups.size() == 3, "3 Logbuch-Fundstücke erwartet")
	for id: String in p.pickups.values():
		check(not Codex.story(id).is_empty(), "Fundstück ohne Story-Fragment: %s" % id)
	check(not p.has_air(), "Kapsel sollte am Anfang kaum Luft haben")


func test_planet_capsule_needs_fire_door_and_breach() -> void:
	var p := _prolog_planet()
	var m := p.crew[0]
	var person: Vector2i = p.targets["person"]
	check(p.find_path(m.tile, person + Vector2i.LEFT).is_empty(), "Ssael ohne geöffnete Luke erreichbar")
	# Neben den Brand stellen: löschen
	check(p.order_move(m, Vector2i(19, 8)), "Kein Weg neben den Brand")
	check(_run_planet(p, func() -> bool: return p.fires.is_empty()), "Brand nicht gelöscht")
	check(p.fires_out == 1, "Gelöschter Brand nicht gezählt")
	# Vor die Luke: aufbrechen
	check(p.order_move(m, Vector2i(19, 7)), "Kein Weg vor die Luke")
	check(_run_planet(p, func() -> bool: return p.doors.is_empty()), "Luke nicht aufgebrochen")
	# Aufs Leck: flicken, danach strömt Luft nach
	check(p.order_move(m, Vector2i(21, 8)), "Kein Weg zum Leck")
	check(_run_planet(p, func() -> bool: return p.breaches.is_empty() and p.has_air()), "Leck nicht geflickt oder keine Luft")
	check(p.order_move(m, person), "Laufbefehl auf Ssael (blockiert) sollte daneben enden")
	check(_run_planet(p, func() -> bool: return p.someone_near("person")), "Ssael nicht erreicht")
	check(m.hp >= 1.0, "Geschützte Figur gestorben")


func test_planet_hazards_and_medkit() -> void:
	var p := _prolog_planet()
	var human := p.crew[1]
	human.tile = Vector2i(16, 4)  # mitten im Gas
	var bot := CrewMember.new("K-7", "androide", Vector2i(17, 4))
	p.crew.append(bot)
	p.update(1.0)
	check(human.hp < human.max_hp, "Gas schadet Atmenden nicht")
	check(bot.hp == bot.max_hp, "Gas schadet Androiden")
	human.tile = p.medkits[0]
	var before := human.hp
	p.update(1.0)
	check(human.hp > before, "Medkit-Station heilt nicht")
	human.hp = 5.0
	human.tile = Vector2i(16, 4)
	p.update(5.0)
	check(human.hp >= 1.0 and p.crew.has(human), "Im Prolog darf niemand sterben")
	p.protected = false
	p.update(5.0)
	check(not p.crew.has(human) and p.lost.has(human), "Ohne Schutz stirbt man im Gas")


func test_planet_all_aboard_and_alarm() -> void:
	var p := _prolog_planet()
	check(not p.all_aboard(), "Startplätze zählen nicht als an Bord")
	for m in p.crew:
		check(p.order_move(m, p.ship_tiles[0]), "Kein Weg zum Schiff")
	check(_run_planet(p, func() -> bool: return p.all_aboard()), "Crew kommt nicht an Bord")
	p.alarm = 2.0
	p.update(3.0)
	check(p.alarm == 0.0, "Countdown läuft nicht ab")


func test_planet_generated_maps_are_valid() -> void:
	for seed_value in range(1, 31):
		var p := PlanetState.generate(seed_value, 2)
		check(p != null and p.validate().is_empty(), "Erzeugte Karte %d: %s" % [seed_value, ", ".join(p.validate()) if p else "null"])
		check(p.size.x >= 9 + 2 * 8 + 8 and p.size.y == 12, "Erzeugte Karte %d hat %s Kacheln" % [seed_value, p.size])
	var a := PlanetState.generate(7, 2)
	var b := PlanetState.generate(7, 2)
	check(a.terrain == b.terrain, "Gleicher Seed, andere Karte")


func test_every_block_combination_is_walkable() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlanetState.BLOCKS_PATH))
	var start: Array = (data.start as Array)[0].rows
	check((data.middle as Array).size() >= 10 and (data.goal as Array).size() >= 6, "Zu wenige Bausteine")
	var goal_ids := {}
	for goal: Dictionary in data.goal:
		goal_ids[goal.id] = true
		for middle: Dictionary in data.middle:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(middle.id + goal.id)
			var mrows: Array = PlanetState.block_rows(middle, rng)
			var rows: Array[String] = []
			for y in start.size():
				rows.append(str(start[y]) + str(mrows[y]) + str(mrows[y]) + str(goal.rows[y]))
			var p := PlanetState.new()
			p.set_rows(rows)
			check(p.validate().is_empty(), "%s + %s: %s" % [middle.id, goal.id, ", ".join(p.validate())])
	# Jede Kette nennt nur Zielstücke, die es gibt
	var book := EventBook.load_default()
	for id: String in book.events:
		for c: Dictionary in book.get_event(id).get("choices", []):
			for o: Dictionary in c.outcomes:
				var goal := str((o.get("walk", {}) as Dictionary).get("goal", ""))
				check(goal == "" or goal_ids.has(goal), "%s: Zielstück %s fehlt" % [id, goal])


func test_upgrade_effect_adds_a_bar_or_scrap() -> void:
	var run := RunState.new(9)
	var sys := run.ship.get_system("sensoren")
	var before := sys.capacity
	run._apply({"upgrade": "sensoren"})
	check(sys.capacity == before + 1, "Effekt upgrade baut die Sensoren nicht aus")
	sys.capacity = int(Upgrades.system_rule("sensoren").max)
	var scrap := run.scrap
	run._apply({"upgrade": "sensoren"})
	check(run.scrap == scrap + RunState.UPGRADE_REFUND, "Volles System gibt keine Rohstoffe")


func test_story_fragments() -> void:
	var ids := Codex.story_ids()
	check(ids.size() >= 10, "Zu wenige Story-Fragmente")
	for id in ids:
		var d := Codex.story(id)
		for key in ["title", "text", "hint", "chapter"]:
			check(str(d.get(key, "")) != "", "Story %s ohne %s" % [id, key])
	var s3 := Codex.story_for_sector(3)
	check(s3.has("sektor2") and s3.has("sektor3") and not s3.has("sektor4"), "Sektor-Fragmente falsch: %s" % [s3])


func test_prolog_ship_run() -> void:
	var run := Prolog.ship_run(20261124, {"Jonas Reil": 70.0, "Ilka Brandt": 5.0})
	check(str(run.enemy_spec().ship).ends_with("jaeger_spaeher.json"), "Prolog-Gegner ist nicht der Jäger-Späher")
	for id: int in run.node().links:
		check(run.map.node(id).type == "leer", "Nachbar im Prolog nicht ruhig")
	for m in run.ship.crew:
		if m.display_name == "Jonas Reil":
			check(m.hp == 70.0, "Verletzung vom Planeten nicht übernommen")
		elif m.display_name == "Ilka Brandt":
			check(m.hp == m.max_hp * Prolog.MIN_HP_SHARE, "Schwer Verletzte kommt nicht mit Mindest-LP an Bord")
	run.pending_battle[run.current] = {}
	var enemy := run.create_enemy()
	check(enemy.layout.id == "jaeger_spaeher" and enemy.weapons.size() == 1, "Späher falsch gebaut")
	var pilot := run.ship.operator_of_system("cockpit")
	check(pilot != null and pilot.display_name == "Mara Voss", "Mara sitzt beim Prolog-Start nicht an der Cockpit-Konsole")
	check(run.ship.can_charge_jump(), "Sprungantrieb lädt beim Prolog-Start nicht")



func test_enemy_flee_chance() -> void:
	var run := RunState.new(20261201, RunState.MODE_HUNT)
	var id := -1
	for n in run.map.nodes:
		if n.type == "kampf":
			id = n.id
			break
	check(id >= 0, "Keine Kampfknoten auf der Karte")
	run.current = id
	run.sector = 1
	check(is_equal_approx(run.enemy_flee_chance(), 0.15), "Sektor 1: Fluchtchance %s statt 0.15" % run.enemy_flee_chance())
	run.sector = 2
	check(is_equal_approx(run.enemy_flee_chance(), 0.35), "Sektor 2: Fluchtchance %s statt 0.35" % run.enemy_flee_chance())
	run.sector = 4
	check(is_equal_approx(run.enemy_flee_chance(), 0.35), "Sektor 4: letzter Wert gilt weiter")
	run.hunter_battle = true
	check(run.enemy_flee_chance() == 0.0, "Jäger dürfen nicht fliehen")
	var prolog := Prolog.ship_run(20261124)
	check(prolog.enemy_flee_chance() == 0.0, "Der Prolog-Späher darf nicht wegspringen")


# --- Planeten im Run ---


func _planet_node(run: RunState) -> int:
	for n in run.map.nodes:
		if n.type == "planet":
			return n.id
	return -1


func test_planets_on_every_map() -> void:
	for s in range(1, 11):
		var run := RunState.new(s)
		var planets := run.map.nodes.filter(func(n: Dictionary) -> bool: return n.type == "planet")
		check(planets.size() == RunState.PLANETS_PER_SECTOR, "Seed %d: %d Planeten statt %d" % [s, planets.size(), RunState.PLANETS_PER_SECTOR])
		for n: Dictionary in planets:
			check(run.events.get_event(run.node_events.get(n.id, "")).get("pool", "") == "planet", "Seed %d: Planet ohne Kette" % s)
	check(RunState.new(5).node_events == RunState.new(5).node_events, "Planeten hängen nicht am Seed")


func _set_sensors(run: RunState, power: int) -> void:
	var sys := run.ship.get_system("sensoren")
	sys.capacity = maxi(sys.capacity, power)
	run.ship.get_system("reaktor").capacity = 20
	while run.ship.remove_power("sensoren"):
		pass
	for i in power:
		run.ship.add_power("sensoren")


func test_sensor_power_reveals_more_of_the_map() -> void:
	check(Sensors.distress_range(1) == 2 and Sensors.distress_range(3) > Sensors.distress_range(1), "Notruf-Reichweite wächst nicht mit den Sensoren")
	check(Sensors.scan_range(1) == 0 and Sensors.scan_range(2) == 1 and Sensors.scan_range(3) == 2, "Scan-Reichweite falsch")
	var run := RunState.new(77)
	_set_sensors(run, 1)
	var neighbor := -1
	for id: int in run.node().links:
		if run.map.node(id).type in ["kampf", "ereignis", "leer"]:
			neighbor = id
	if neighbor < 0:
		return
	check(run.scanned_type(neighbor) == "", "Sensorstufe 1 zeigt schon Systemtypen")
	_set_sensors(run, 2)
	check(run.sensor_level() == 2 and run.scanned_type(neighbor) == run.map.node(neighbor).type, "Sensorstufe 2 zeigt den Nachbarn nicht")
	run.visited[neighbor] = true
	check(run.scanned_type(neighbor) == "", "Besuchtes System gilt noch als Scan")


func test_planet_scan_depends_on_sensor_level() -> void:
	var book := EventBook.load_default()
	for id in book.ids_in_pool("planet"):
		var scan: Dictionary = book.get_event(id).get("scan", {})
		for key in ["klima", "leben", "gefahr", "fund"]:
			check(str(scan.get(key, "")) != "", "Planetenkette %s: scan.%s fehlt" % [id, key])
	var run := RunState.new(5)
	var planet := _planet_node(run)
	check(planet >= 0, "Kein Planet auf der Karte")
	_set_sensors(run, 0)
	var off := run.planet_scan(planet)
	check(off.size() == 1 and off[0].contains("ohne Energie"), "Ohne Energie kein Hinweis: %s" % [off])
	var sizes: Array[int] = []
	for level in [1, 2, 3]:
		_set_sensors(run, level)
		sizes.append(run.planet_scan(planet).size())
	var scan: Dictionary = run.events.get_event(run.node_events[planet]).get("scan", {})
	var full := run.planet_scan(planet)
	check(full.has(str(scan.fund)), "Stufe 3 zeigt den Fund nicht: %s" % [full])
	_set_sensors(run, 1)
	check(not run.planet_scan(planet).has(str(scan.fund)) and run.planet_scan(planet).has(str(scan.klima)), "Stufe 1 zeigt zu viel oder kein Klima")
	check(sizes[0] < sizes[1], "Stufe 2 zeigt nicht mehr als Stufe 1: %s" % [sizes])


func test_every_planet_chain_reaches_a_walk() -> void:
	var book := EventBook.load_default()
	var chains := book.ids_in_pool("planet")
	check(chains.size() >= 9, "Weniger als 9 Planetenketten: %d" % chains.size())
	for id in chains:
		# Breitensuche über next/walk: Jede Kette hat eine begehbare Stufe und 3+ Stufen
		var seen := {id: true}
		var queue: Array[String] = [id]
		var walks := 0
		while not queue.is_empty():
			var e := book.get_event(queue.pop_front())
			for c: Dictionary in e.choices:
				for o: Dictionary in c.outcomes:
					var nexts: Array[String] = []
					if o.has("next"):
						nexts.append(str(o.next))
					var walk: Dictionary = o.get("walk", {})
					if not walk.is_empty():
						walks += 1
						nexts.append(str(walk.next))
						nexts.append(str(walk.get("fail", walk.next)))
					for n in nexts:
						if not seen.has(n):
							seen[n] = true
							queue.append(n)
		check(walks >= 1, "%s: keine begehbare Stufe" % id)
		check(seen.size() >= 3, "%s: nur %d Stufen" % [id, seen.size()])


func test_planet_landing_costs_front_in_hunt() -> void:
	for mode in [RunState.MODE_HUNT, RunState.MODE_ENDLESS]:
		var run := RunState.new(4, mode)
		var id := _planet_node(run)
		run.current = id
		run.visited[id] = true
		run.node_events[id] = "p_giftmond"
		run._open_node_dialog()
		check(not run.dialog.is_empty(), "Planet öffnet keinen Dialog")
		var front := run.front
		run.choose(0)  # Landen
		if mode == RunState.MODE_HUNT:
			check(is_equal_approx(run.front, front + run.front_step()), "Landen rückt die Front nicht vor")
		else:
			check(run.front == front, "Landen im Endlos-Modus ändert die Front")


func _start_walk(run: RunState) -> void:
	run.node_events[run.current] = "p_giftmond"
	run._open_node_dialog()
	run.choose(0)  # Landen -> Ergebnis
	run.choose(0)  # Weiter -> Stufe „Durch den Nebel“
	run.choose(0)  # Außenteam -> Ergebnis
	run.choose(0)  # Außenteam wählen -> begehbare Karte


func test_away_mission_blocks_run_and_applies_results() -> void:
	var run := RunState.new(8)
	run.current = _planet_node(run)
	_start_walk(run)
	check(not run.away.is_empty() and run.dialog.is_empty(), "Außeneinsatz startet nicht")
	check(not run.can_jump_to(run.node().links[0]) and not run.needs_battle() and not run.can_refit(), "Während des Außeneinsatzes geht Sprung/Ausbau")
	var p := run.away_planet()
	check(p != null and p.validate().is_empty(), "Karte des Außeneinsatzes ungültig")
	var a: CrewMember = run.ship.crew[0]
	var b: CrewMember = run.ship.crew[1]
	var scrap := run.scrap
	var crew_before := run.ship.crew.size()
	run.finish_away(true, {a.display_name: 40.0, b.display_name: 0.0}, 2)
	check(run.away.is_empty(), "Außeneinsatz nicht beendet")
	check(is_equal_approx(a.hp, 40.0), "Verletzung kommt nicht an Bord")
	check(run.ship.crew.size() == crew_before - 1 and not run.ship.crew.has(b), "Tote Crew bleibt an Bord")
	check(run.scrap > scrap, "Fundstücke bringen nichts")
	check(run._ctx.get("id", "") == "p_giftmond_tanks", "Erfolg führt nicht zur nächsten Stufe")


func test_away_mission_failure_and_save() -> void:
	var run := RunState.new(9)
	run.current = _planet_node(run)
	_start_walk(run)
	var loaded := SaveGame.from_dict(SaveGame.to_dict(run))
	check(loaded != null and loaded.away == run.away, "Außeneinsatz wird nicht gespeichert")
	run.finish_away(false, {})
	check(run._ctx.get("id", "") == "p_giftmond_leer", "Abbruch führt nicht zum Fehlschlag")


func test_planet_generated_goals_reachable() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlanetState.BLOCKS_PATH))
	for g: Dictionary in data.goal:
		for seed_value in range(1, 16):
			for middle in [1, 2, 3]:
				var p := PlanetState.generate(seed_value, middle, PlanetState.BLOCKS_PATH, str(g.id))
				check(p.validate().is_empty(), "Ziel %s, Seed %d: %s" % [g.id, seed_value, ", ".join(p.validate())])



# --- Bosse je Sektor (BossMechanic) ---


## Bosskampf in Sektor `sector` der Jagd: Run, Gegner aus dem Spiel und Battle mit Kniff.
func _boss_battle(sector: int, seed_value := 77) -> Battle:
	var run := RunState.new(seed_value)
	run.sector = sector
	run.current = run.map.boss_id()
	var enemy := run.create_enemy()
	var battle := Battle.new(run.ship, enemy, seed_value)
	battle.setup_boss(run.boss_def().get("mechanic", {}))
	return battle


func test_each_hunt_sector_has_its_own_boss() -> void:
	var run := RunState.new(5)
	var ships := []
	for s in range(1, RunState.HUNT_SECTORS + 1):
		var b := run.boss_def(s)
		check(not b.is_empty() and int(b.sector) == s, "Sektor %d ohne eigenen Boss" % s)
		check(Codex.ship(str(b.ship)).size() > 0, "Bossschiff %s fehlt in data/ships" % b.ship)
		check(str(b.get("intro", "")) != "", "Boss %s ohne Funkspruch" % b.id)
		ships.append(b.ship)
	check(ships.size() == 4 and ships[0] != ships[1] and ships[2] != ships[3], "Bosse wiederholen sich in der Jagd")
	for id in ["boss_rotzahn", "boss_schleier", "boss_hornisse"]:
		check(Codex.story(id).size() > 0, "Story-Fragment %s fehlt" % id)


func test_rotzahn_switches_weapons_in_phases() -> void:
	var battle := _boss_battle(1)
	var e := battle.enemy
	check(battle.boss.kind == BossMechanic.PHASES, "Rotzahn hat keine Phasen")
	check(e.weapons[0].id == "schwerer_laser", "Rotzahn beginnt nicht mit dem Schwerlaser")
	e.hull = int(e.max_hull * 0.6)
	battle.boss.update(0.1)
	check(battle.boss.phase == 1 and e.weapons.all(func(w: Weapon) -> bool: return w.id in ["brandkanone", "bordkanone"]), "Phase 2 ohne Brandkanonen")
	check(battle.take_events().any(func(ev: Dictionary) -> bool: return ev.type == "boss_phase" and ev.text != ""), "Phasenwechsel ohne Ansage")
	e.hull = int(e.max_hull * 0.3)
	battle.boss.update(0.1)
	check(battle.boss.phase == 2 and e.weapons.any(func(w: Weapon) -> bool: return w.id == "torpedo"), "Phase 3 ohne Torpedo")
	e._rebalance()
	for w in e.weapons:
		check(w.powered, "%s hat nach dem Phasenwechsel keine Energie" % w.id)
	battle.boss.update(0.1)
	check(battle.boss.phase == 2, "Mehr Phasen als vorgesehen")


func test_schleier_cloaks_and_holds_player_fire() -> void:
	var battle := _boss_battle(2)
	var boss := battle.boss
	check(boss.kind == BossMechanic.CLOAK, "Schleier ohne Tarnung")
	check(int(battle.enemy.boarding.get("waves", 0)) > 0 and battle.enemy.layout.room_index_by_id("teleporter") >= 0, "Schleier entert nicht")
	boss.update(24.9)
	check(not boss.cloaked and not boss.blocks_player_fire(), "Getarnt vor 25 s")
	boss.update(0.2)
	check(boss.cloaked and boss.blocks_player_fire() and is_equal_approx(boss.evasion_bonus(), 0.6), "Nach 25 s nicht getarnt")
	# Spielerwaffe geladen und mit Ziel: Sie hält das Feuer, solange er getarnt ist
	var w := battle.player.weapons[0]
	w.charge = w.charge_time
	battle.set_weapon_target(0, 0)
	battle.projectiles.clear()
	battle.update(0.01)
	check(not battle.projectiles.any(func(p: Dictionary) -> bool: return p.player), "Getarnt trotzdem beschossen")
	boss.update(6.1)
	check(not boss.cloaked, "Tarnung endet nicht nach 6 s")


func test_hornisse_launches_drones_until_hangar_is_hit() -> void:
	var battle := _boss_battle(3)
	var boss := battle.boss
	check(boss.kind == BossMechanic.CARRIER and boss.hangar_room() >= 0, "Hornisse ohne Hangar")
	boss.update(12.1)
	check(boss.drones.size() == 1, "Keine Drohne nach 12 s")
	var shots := battle.projectiles.size()
	boss.update(1.6)
	check(battle.projectiles.size() == shots + 1 and battle.projectiles.back().weapon == -1, "Drohne schießt nicht")
	# Drohnenschuss einschlagen lassen: kein Absturz ohne Waffe
	battle.projectiles.back().time = 99.0
	battle._move_projectiles(0.01)
	for i in 3:
		boss.on_hit(boss.hangar_room(), 1)
	check(boss.hangar_down, "Hangar fällt nach 3 Treffern nicht aus")
	check(boss.drones.is_empty(), "Drohnen fliegen trotz zerstörtem Hangar weiter")
	check(battle.events.any(func(ev: Dictionary) -> bool: return ev.type == "hangar_down" and int(ev.drones) == 1), "Abgeschaltete Drohne nicht gemeldet")
	shots = battle.projectiles.size()
	boss.update(60.0)
	check(boss.drones.is_empty() and battle.projectiles.size() == shots, "Ohne Hangar starten oder schießen Drohnen")
	# Ein reparierter Balken reicht nicht: erst ganz heil gehen die Drohnen wieder los
	var sys := boss.hangar()
	sys.damage = 1
	boss.update(0.1)
	check(boss.hangar_down, "Halb reparierter Hangar startet wieder")
	sys.damage = 0
	boss.update(0.1)
	check(not boss.hangar_down, "Ganz reparierter Hangar bleibt aus")
	boss.update(12.1)
	check(boss.drones.size() == 1, "Nach der Reparatur keine Drohne")
	for i in 10:
		boss.update(5.0)
	check(boss.drones.size() <= 2, "Mehr Drohnen als erlaubt")


func test_each_boss_has_its_own_loot() -> void:
	var run := RunState.new(21)
	var bonuses := {}
	for sec in range(1, RunState.HUNT_SECTORS + 1):
		run.sector = sec
		var def := run.boss_def()
		check(def.has("reward") and not (def.get("bonus", {}) as Dictionary).is_empty(), "Boss %s ohne eigene Beute" % def.get("id", sec))
		bonuses[JSON.stringify(def.bonus)] = true
		var loot := run.boss_loot()
		var span: Array = def.reward.scrap
		check(int(loot.scrap) >= int(span[0]) and int(loot.scrap) <= int(span[1]) * 2, "Boss %s: Rohstoffe %d außerhalb %s" % [def.id, loot.scrap, span])
		for key: String in def.bonus:
			check(loot.has(key), "Boss %s: Bonus %s fehlt in der Beute" % [def.id, key])
	check(bonuses.size() == RunState.HUNT_SECTORS, "Bosse teilen sich ihre Beute")
	# Rotzahn: Brandkanone landet an Bord
	run.sector = 1
	run._apply(run.boss_loot())
	check(run.ship.all_weapon_ids().has("brandkanone"), "Rotzahn bringt keine Brandkanone")
	# Schleier: Perk; doppelt wird zu Rohstoffen
	run.sector = 2
	run._apply(run.boss_loot())
	check(run.ship.has_perk("ausweichduesen"), "Schleier bringt keine Ausweichdüsen")
	var scrap := run.scrap
	run._apply({"perk": "ausweichduesen"})
	check(run.scrap > scrap, "Doppelter Perk wird nicht zu Rohstoffen")


func test_hornisse_crew_repairs_hangar() -> void:
	var battle := _boss_battle(3)
	var boss := battle.boss
	var hangar := boss.hangar()
	check(hangar != null and hangar.capacity == 3 and battle.enemy.layout.room_of_system(BossMechanic.HANGAR) == boss.hangar_room(), "Hangar ist kein System im Hangarraum")
	check(hangar.is_passive() and hangar.level() == 3, "Hangar braucht Energie")
	for i in 3:
		boss.on_hit(boss.hangar_room(), 1)
	check(boss.hangar_down and hangar.usable() == 0, "Hangar nach 3 Treffern nicht zerstört")
	battle.take_events()
	var up := false
	for i in 600:
		battle.enemy.update(0.1)
		battle._enemy_ai(0.1)
		boss.update(0.1)
		for e in battle.take_events():
			up = up or e.type == "hangar_up"
		if up:
			break
	check(up and not boss.hangar_down, "Gegner-Crew repariert den Hangar nicht")
	var before := boss.drones.size()
	boss.update(float(boss.config.get("first", 12.0)) + 0.1)
	check(boss.drones.size() > before, "Nach der Reparatur starten keine Drohnen mehr")


func test_flagship_folds_at_half_hull() -> void:
	var battle := _boss_battle(4)
	var boss := battle.boss
	var e := battle.enemy
	check(boss.kind == BossMechanic.FOLD, "Flaggschiff ohne Faltkern")
	check(e.boarding.get("self_destruct", false), "Flaggschiff ohne Selbstzerstörung")
	var before := []
	for r: Dictionary in e.layout.rooms:
		before.append(r.system)
	e.shield_layers = 0
	e.hull = int(e.max_hull * 0.5)
	boss.update(0.1)
	check(boss.phase == 1 and e.shield_layers == e.max_shield_layers(), "Phase 2 ohne volle Schilde")
	check(battle.take_events().any(func(ev: Dictionary) -> bool: return ev.type == "fold" and ev.first), "Faltung ohne Ereignis")
	# Systeme bleiben vollständig, jede Konsole hat wieder ihre Person
	var after := []
	for r: Dictionary in e.layout.rooms:
		after.append(r.system)
	var a := before.duplicate()
	var b := after.duplicate()
	a.sort()
	b.sort()
	check(a == b, "Faltung verliert oder verdoppelt Systeme")
	for m in e.crew:
		if m.home_tile != Vector2i(-1, -1):
			var room := e.layout.room_index_at(m.home_tile)
			check(room >= 0 and e.layout.console_of(room) == m.home_tile, "%s hat nach der Faltung keine Konsole" % m.display_name)
	for i in 400:
		e.update(0.1)
	check(e.operator_of_system("cockpit") != null, "Nach der Faltung sitzt niemand im Cockpit")
	boss.update(20.1)
	check(battle.take_events().any(func(ev: Dictionary) -> bool: return ev.type == "fold" and not ev.first), "Keine weitere Faltung nach 20 s")


func test_finale_has_three_endings() -> void:
	var saved: Dictionary = Codex._known.get(Codex.KIND_STORY, {}).duplicate()
	var evidence := ["logbuch_flucht", "die_gefalteten", "hal_imre_aufnahme"]
	for sid in evidence:
		Codex._known[Codex.KIND_STORY].erase(sid)
	Codex._known[Codex.KIND_STORY]["logbuch_flucht"] = true
	for pick in 3:
		var run := RunState.new(8)
		run.sector = RunState.HUNT_SECTORS
		run.current = run.map.boss_id()
		run.finish_battle("sieg")
		check(run.dialog.choices.size() == 3, "Finale ohne drei Enden")
		if pick == 2:
			check(not run.dialog.choices[2].enabled and "1 von 3" in run.dialog.choices[2].text,
				"Drittes Ende ohne Beweise nicht ausgegraut: %s" % run.dialog.choices[2].text)
			check(not run.choose(2), "Ausgegrautes Ende wählbar")
			for sid in evidence:
				Codex._known[Codex.KIND_STORY][sid] = true
			run = RunState.new(8)
			run.sector = RunState.HUNT_SECTORS
			run.current = run.map.boss_id()
			run.finish_battle("sieg")
			check(run.dialog.choices[2].enabled, "Drittes Ende mit allen Beweisen ausgegraut")
		run.choose(pick)
		check(run.result == "geschafft" and run.ending == ["konkordat", "zerstoert", "anklage"][pick], "Ende %d nicht gesetzt" % pick)
		check(Codex.story("ende_" + run.ending).size() > 0, "Story-Fragment zum Ende %s fehlt" % run.ending)
		check(Cutscenes.exists("ende_" + run.ending), "Zwischensequenz zum Ende %s fehlt" % run.ending)
	Codex._known[Codex.KIND_STORY] = saved
	Codex.save()


## Jede Jagd-Sektorkarte hat genau ein Faltkern-Ereignis auf einem Ereignisknoten, passend zum Sektor;
## im Endlosmodus keines.
func test_faltkern_event_in_every_hunt_sector() -> void:
	for seed_value in [3, 17, 99]:
		for sector in range(1, RunState.HUNT_SECTORS + 1):
			var run := RunState.new(seed_value)
			run.sector = sector
			run._setup_sector()
			var found: Array[String] = []
			for nid: int in run.node_events:
				var e := run.events.get_event(run.node_events[nid])
				if e.get("pool", "") == "faltkern":
					found.append(e.id)
					check(run.map.node(nid).type == "ereignis", "Faltkern-Ereignis nicht auf Ereignisknoten")
					check(int(e.get("from_sector", 1)) <= sector, "%s zu früh in Sektor %d" % [e.id, sector])
			check(found.size() == 1, "Sektor %d: %d Faltkern-Ereignisse" % [sector, found.size()])
	var endless := RunState.new(3, RunState.MODE_ENDLESS)
	for nid: int in endless.node_events:
		check(endless.events.get_event(endless.node_events[nid]).get("pool", "") != "faltkern", "Faltkern-Ereignis im Endlosmodus")


## Bevorzugt Ereignisse mit noch unbekanntem Fragment; sind alle bekannt, kommt trotzdem eines.
func test_faltkern_prefers_unknown_fragments() -> void:
	var saved: Dictionary = Codex._known.get(Codex.KIND_STORY, {}).duplicate()
	var run := RunState.new(5)
	for id in run.events.ids_in_pool("faltkern"):
		for sid in run.events.story_reveals(id):
			Codex._known[Codex.KIND_STORY][sid] = true
	Codex._known[Codex.KIND_STORY].erase("hal_imre_aufnahme")
	var rng := RandomNumberGenerator.new()
	for i in 20:
		rng.seed = i
		check(run.pick_faltkern(4, rng) == "f_hal_imre", "Unbekanntes Fragment nicht bevorzugt")
	Codex._known[Codex.KIND_STORY]["hal_imre_aufnahme"] = true
	check(run.pick_faltkern(1, rng) == "f_echo_stimme", "Sektor 1 ohne Faltkern-Ereignis, wenn alles bekannt ist")
	Codex._known[Codex.KIND_STORY] = saved
	Codex.save()


## Effekt story als Liste, crew_add mit festem Namen (Iyen Thal).
func test_story_list_and_named_recruit() -> void:
	var saved: Dictionary = Codex._known.get(Codex.KIND_STORY, {}).duplicate()
	Codex._known[Codex.KIND_STORY].erase("varen_kollegin")
	Codex._known[Codex.KIND_STORY].erase("stillfaltung")
	var run := RunState.new(4)
	while run.ship.crew.size() >= RunState.MAX_CREW:
		run.ship.crew.pop_back()
	var parts: Array = run._apply({"story": ["varen_kollegin", "stillfaltung"], "crew_add": 1, "species": "veyari", "name": "Iyen Thal"})
	check(Codex.is_known(Codex.KIND_STORY, "varen_kollegin") and Codex.is_known(Codex.KIND_STORY, "stillfaltung"), "Fragment-Liste nicht freigeschaltet")
	check(run.ship.crew.any(func(m: CrewMember) -> bool: return m.display_name == "Iyen Thal" and m.species == "veyari"), "Iyen Thal nicht an Bord")
	check(parts.size() >= 3, "Meldungen fehlen: %s" % str(parts))
	Codex._known[Codex.KIND_STORY] = saved
	Codex.save()


## Zwischensequenzen: gültiges Format, bekannte Szenen, je Boss und Ende eine, Gesehen-Merker.
func test_cutscenes_are_valid() -> void:
	var errors := Cutscenes.validate()
	check(errors.is_empty(), "Zwischensequenzen: %s" % ", ".join(errors))
	for id in ["aufbruch", "sektor_2", "sektor_3", "sektor_4", "finale", "boss_rotzahn", "boss_schleier", "boss_hornisse", "boss_flaggschiff"]:
		check(Cutscenes.exists(id), "Zwischensequenz %s fehlt" % id)
	var saved: Dictionary = Codex._known.get(Codex.KIND_CUTSCENE, {}).duplicate()
	Codex._known[Codex.KIND_CUTSCENE].erase("sektor_2")
	check(Cutscenes.is_new("sektor_2") and Cutscenes.for_story("sektor2") == "", "Ungesehene Szene nicht neu oder im Lexikon")
	Codex._known[Codex.KIND_CUTSCENE]["sektor_2"] = true
	check(not Cutscenes.is_new("sektor_2") and Cutscenes.for_story("sektor2") == "sektor_2", "Gesehene Szene nicht gemerkt")
	check(not Cutscenes.is_new("gibt_es_nicht"), "Unbekannte Szene gilt als neu")
	Codex._known[Codex.KIND_CUTSCENE] = saved
	Codex.save()



## Integration: Mit vier Reitern lagen sie auf schmalen Bildschirmen (4:3, Breite ~292) links
## außerhalb bzw. über dem Titel. Dann bekommen sie eine eigene Zeile.
func test_codex_story_list_pages_instead_of_shrinking() -> void:
	var room := 216.0 - 26.0 - 4.0  # 16:9, Liste unter der Titelzeile
	var count := Codex.story_ids().size()
	check(count >= 22, "Weniger Story-Fragmente als erwartet: %d" % count)
	var per_page := HudStyle.codex_page_size(room, count)
	check(per_page < count and per_page >= 10, "Story-Liste blättert nicht oder zeigt zu wenig: %d" % per_page)
	check(per_page * HudStyle.CODEX_MIN_ITEM_H + HudStyle.CODEX_ARROW_H <= room, "Seite plus Pfeile passt nicht")
	check(HudStyle.codex_page_size(room, 5) == 5, "Kurze Liste blättert unnötig")
	check(HudStyle.codex_scroll(0, 1, room, count) == mini(per_page, count - per_page), "Blättern springt nicht um eine Seite")
	var last := 0
	for i in 5:
		last = HudStyle.codex_scroll(last, 1, room, count)
	check(last == count - per_page, "Blättern landet nicht auf der letzten Seite")
	var back := last
	for i in 5:
		back = HudStyle.codex_scroll(back, -1, room, count)
	check(back == 0, "Zurückblättern landet nicht am Anfang")
	check(HudStyle.codex_page_size(216.0 - 42.0 - 4.0, count) >= 8, "Auf 4:3 zu wenige Einträge je Seite")


func test_codex_tabs_fit_on_narrow_screen() -> void:
	check(HudStyle.codex_tabs_need_own_row(292.0), "Lexikon-Reiter auf 4:3 nicht in eigener Zeile")
	check(not HudStyle.codex_tabs_need_own_row(384.0), "Lexikon-Reiter auf 16:9 unnötig in eigener Zeile")
	check(HudStyle.codex_tabs_x(292.0) < 0.0, "Testannahme: Reiter ragen auf 4:3 aus dem Bild")


## Integrations-Prüfung: Ohne lebende Crew feuert der Gegner während der Selbstzerstörung nicht mehr.
func test_crewless_enemy_holds_fire_during_self_destruct() -> void:
	var player := _player_with_teleporter(1)
	var enemy := _boarding_enemy(2, 0, true)
	var battle := Battle.new(player, enemy, 9)
	battle.beam_over(enemy.layout.room_index_by_id("antrieb"))
	for member: CrewMember in enemy.crew.duplicate():
		enemy.hurt(member, 1000.0)
	battle.update(0.1)
	while enemy.add_power("waffen"):
		pass
	for w in enemy.weapons:
		w.charge = w.charge_time
		w.target = 0
	check(enemy.weapons.any(func(w: Weapon) -> bool: return w.is_ready()), "Testaufbau: keine Gegnerwaffe bereit")
	battle.projectiles.clear()
	battle.update(0.1)
	check(not battle.projectiles.any(func(p: Dictionary) -> bool: return not p.player), "Gegner ohne Crew feuert weiter")


## Integrations-Prüfung: Auf den getarnten Schleier lässt sich nicht beamen.
func test_no_beaming_onto_cloaked_boss() -> void:
	var boss_battle := _boss_battle(2)
	var player := _player_with_teleporter(1)
	var battle := Battle.new(player, boss_battle.enemy, 3)
	battle.setup_boss(boss_battle.boss.config)
	battle.boarding.charge = 1.0
	check(battle.boarding.can_beam_over(), "Testaufbau: Teleporter nicht bereit")
	battle.boss.update(25.1)
	check(battle.target_cloaked(), "Schleier nicht getarnt")
	check(battle.beam_over(0) == 0 and player.away.is_empty(), "Beamen auf getarntes Schiff möglich")


## Endlos-Modus: keine Bosse, dafür Elite-Gegner je Sektor (stärker, mehr Beute); die Jagd hat keine.
func test_endless_has_elite_enemies_instead_of_bosses() -> void:
	var hunt := RunState.new(41)
	check(hunt.elite_ids().is_empty(), "Elite-Gegner in der Jagd")
	var run := RunState.new(41, RunState.MODE_ENDLESS)
	for s in [1, 2, 5]:
		run.sector = s
		run._setup_sector()
		check(run.map.count_type("boss") == 0, "Boss im Endlos-Modus (Sektor %d)" % s)
	run = RunState.new(41, RunState.MODE_ENDLESS)
	var elites := run.elite_ids()
	check(elites.size() == 2, "Sektor 1: 2 Elite-Gegner erwartet, %d gefunden" % elites.size())
	check(elites == run.elite_ids(), "Elite-Knoten nicht fest")
	var id: int = elites[0]
	check(run.map.node(id).type == "kampf", "Elite auf einem Nicht-Kampfknoten")
	var normal := -1
	for n: Dictionary in run.map.nodes:
		if n.type == "kampf" and not elites.has(n.id) and n.column == run.map.node(id).column:
			normal = n.id
	var spec := run.enemy_spec(id)
	check(spec.get("elite", false) and int(spec.hull_bonus) >= 7 and int(spec.shield_bonus) >= 1, "Elite-Gegner nicht stärker: %s" % spec)
	if normal >= 0:
		check(int(spec.hull_bonus) > int(run.enemy_spec(normal).hull_bonus), "Elite nicht stärker als normaler Gegner derselben Spalte")
	# Beute: mehr Rohstoffe und Treibstoff als ein normaler Sieg im selben Knoten
	var a := RunState.new(41, RunState.MODE_ENDLESS)
	var b := RunState.new(41, RunState.MODE_ENDLESS)
	a.current = id
	b.current = id
	b._enemy_table = b._enemy_table.duplicate(true)
	b._enemy_table.erase("elite")
	var sa := a.scrap
	var fa := a.fuel
	a.finish_battle("sieg")
	b.finish_battle("sieg")
	check(a.fuel > fa, "Elite-Sieg ohne Treibstoff")
	check(a.scrap > b.scrap, "Elite-Sieg bringt nicht mehr Rohstoffe")
	run.sector = 7
	check(run.elite_ids().size() == 4, "Sektor 7: höchstens 4 Elite-Gegner erwartet")


# --- Luft, sichtbare Tempo-Boni, Posen der Figuren ---

func test_oxygen_runs_low_without_life_support() -> void:
	var state := _quiet_state()
	while state.remove_power("lebenserhaltung"):
		pass
	_settle(state, 10.0)
	var air := state.average_oxygen()
	check(air < 0.95 and air > 0.85, "Ohne Lebenserhaltung sollte die Luft um 1 %%/s sinken: %.2f" % air)
	_settle(state, 100.0)
	check(state.average_oxygen() < ShipState.O2_LOW, "Luft wird ohne Lebenserhaltung nicht knapp")
	state.add_power("lebenserhaltung")
	_settle(state, 26.0)
	check(state.average_oxygen() > 0.99, "Stufe 1 füllt das Schiff nicht in 25 s auf: %.2f" % state.average_oxygen())


func test_full_life_support_nearly_holds_vacuum() -> void:
	var state := _quiet_state()
	var ls := state.get_system("lebenserhaltung")
	ls.capacity = 3
	while state.remove_power("schilde"):
		pass
	while state.add_power("lebenserhaltung"):
		pass
	check(state.level("lebenserhaltung") == 3, "Lebenserhaltung nicht auf Stufe 3")
	var room := state.layout.room_index_at(state.layout.airlocks[0].tile)
	state.toggle_airlock(0)
	_settle(state, 10.0)
	check(state.oxygen[room] > 0.6 and state.oxygen[room] < 1.0,
		"Volle Lebenserhaltung sollte die offene Schleuse fast ausgleichen: %.2f" % state.oxygen[room])
	state.toggle_airlock(0)
	var medbay := state.layout.room_index_by_id("medbay")
	state.start_breach(Vector2i(2, 6))
	_settle(state, 10.0)
	check(state.oxygen[medbay] > 0.9, "Volle Lebenserhaltung hält ein Leck nicht: %.2f" % state.oxygen[medbay])


func test_skill_shows_in_timers() -> void:
	var state := _quiet_state()
	var schilde := state.layout.room_index_by_id("schilde")
	state.shield_layers = 0
	var alone := state.shield_seconds_left()
	var op := state.add_crew("Schild", "mensch", state.layout.console_of(schilde))
	state.update(0.01)
	check(state.shield_seconds_left() < alone, "Besetzte Schildkonsole verkürzt die Restzeit nicht")
	var w := state.weapons[0]
	check(is_equal_approx(w.seconds_left(2.0), w.seconds_left(1.0) / 2.0), "Waffen-Restzeit hängt nicht am Tempo")
	# Reparatur: erfahrene Crew braucht sichtbar weniger Zeit
	state.crew.erase(op)
	state.take_hit(schilde, 1)
	var rookie := state.add_crew("Neu", "mensch", state.layout.console_of(schilde))
	state.update(0.1)
	var slow := state.repair_seconds_left("schilde")
	check(slow < INF and slow > 0.0, "Keine Reparatur-Restzeit: %s" % slow)
	rookie.experience[CrewMember.REPAIR_SKILL] = 5.0
	state.update(0.1)
	var fast := state.repair_seconds_left("schilde")
	check(fast < slow * 0.75, "Erfahrung verkürzt die Reparatur nicht sichtbar: %.2f -> %.2f" % [slow, fast])


func test_crew_sheets_have_poses() -> void:
	var member := CrewMember.new("Mara Voss", "mensch", Vector2i(1, 1))
	var sprite := Sprite2D.new()
	CrewArt.setup_sprite(sprite, CrewArt.sheet_of(member.species, member.gender, member.look))
	check(sprite.vframes == 7, "Sheet ohne Posen: %d Zeilen" % sprite.vframes)
	check(CrewArt.frame_of(sprite, member, 0.0) == 0, "Stehen ist nicht Bild 0")
	member.activity = "reparieren"
	check(CrewArt.frame_of(sprite, member, 0.0) / 4 in [CrewArt.POSE_WORK, CrewArt.POSE_WORK + 1], "Keine Arbeitspose")
	member.activity = "kaempfen"
	check(CrewArt.frame_of(sprite, member, 0.0) / 4 in [CrewArt.POSE_FIGHT, CrewArt.POSE_FIGHT + 1], "Keine Kampfpose")
	member.activity = ""
	member.path = [Vector2i(2, 1)]
	member.facing = Vector2i.RIGHT
	var f := CrewArt.frame_of(sprite, member, 0.0)
	check(f / 4 in [CrewArt.POSE_WALK, CrewArt.POSE_WALK + 1] and f % 4 == 3, "Keine Gehpose nach rechts: %d" % f)
	sprite.free()


# --- Fremde Schiffe als Außenhülle, Landungsshuttle ---

func test_event_ships_show_exterior() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events.json"))
	var with_ship := 0
	for e: Dictionary in data.events:
		var ship_id := str(e.get("ship", ""))
		if ship_id == "" or ship_id == RunState.ENEMY_SHIP:
			continue  # @gegner: der Gegner am Kampfknoten (test_parley_shows_enemy_and_peace_skips_battle)
		with_ship += 1
		var path := "res://data/ships/%s.json" % ship_id
		check(FileAccess.file_exists(path), "Ereignis %s: Schiff %s fehlt" % [e.id, ship_id])
		var layout := ShipLayout.load_json(path)
		check(ResourceLoader.exists(layout.sprite_path.get_basename() + "_aussen.png"),
			"Keine Außenhülle für %s (tools/artgen/exteriors.py)" % ship_id)
	check(with_ship >= 10, "Zu wenige Ereignisse mit fremdem Schiff: %d" % with_ship)
	var run := RunState.new(3, RunState.MODE_HUNT, BASE)
	run._open_event("piratenzoll")
	check(run.dialog.get("ship", "") == "piraten_kutter", "Dialog kennt das Schiff nicht")
	run.choose(0)
	check(run.dialog.get("ship", "") == "piraten_kutter", "Ergebnis-Dialog verliert das Schiff")
	check(ResourceLoader.exists("res://assets/ships/shuttle.png"), "Landungsshuttle fehlt")


func test_player_ships_have_own_layouts() -> void:
	for id: String in ["frachter", "korvette", "schlepper"]:
		var cfg := {"ship": id, "difficulty": "schwer"}
		var ship := RunState.create_player_ship(cfg)
		check(ship.layout.validate().is_empty(), "%s: %s" % [id, ship.layout.validate()])
		check(ship.crew.size() >= 3, "%s: Startcrew fehlt (%d)" % [id, ship.crew.size()])
		var captain := ship.crew[0]
		check(ship.layout.room_index_at(captain.tile) == ship.layout.room_of_system("cockpit"), "%s: Captain nicht im Cockpit" % id)
		check(ship.free_expansion_room() >= 0, "%s: kein Erweiterungsraum" % id)
		for system in ["cockpit", "waffen", "schilde", "antrieb", "reaktor", "sensoren", "medbay", "lebenserhaltung"]:
			check(ship.layout.room_of_system(system) >= 0, "%s: Raum %s fehlt" % [id, system])
		check(ResourceLoader.exists(ship.layout.sprite_path), "%s: Bild fehlt" % id)
		var run := RunState.new(5, RunState.MODE_HUNT, cfg)
		check(run.ship.layout.id == ship.layout.id, "%s: Run baut ein anderes Schiff" % id)
	check(RunState.create_player_ship({"ship": "korvette"}).layout.id == "korvette", "Korvette nutzt nicht ihren Grundriss")


func test_gas_drifts_and_vents_fill() -> void:
	var p := PlanetState.new()
	p.id = "gastest"
	p.set_rows([
		"##########",
		"#........#",
		"#...~~...#",
		"#...~~...#",
		"#........#",
		"#Q.......#",
		"#~~......#",
		"##########",
	])
	var start := {}
	for t: Vector2i in p.terrain:
		if p.is_gas(t):
			start[t] = true
	check(start.size() == 5 and p.is_gas(Vector2i(1, 5)) and not p.is_gas(Vector2i(1, 6)), "Gas am Start falsch: %s" % [start.keys()])
	var moved := false
	var freed := false
	for i in 30:
		p._update_gas(0.25)
		for t: Vector2i in start:
			if not p.is_gas(t) and t.y < 5:
				freed = true
		for t: Vector2i in p._gas:
			if not start.has(t) and t.y < 5:
				moved = true
	check(moved and freed, "Gaswolke treibt nicht und gibt keine Kachel frei")
	check(p.is_gas(Vector2i(1, 6)) and p.is_gas(Vector2i(2, 6)), "Quelle füllt ihr Feld nicht")
	for t: Vector2i in p._gas:
		check(not (p.char_at(t) in PlanetState.BLOCKED), "Gas auf Fels bei %s" % t)


func test_labyrinth_blocks_are_solvable() -> void:
	for seed_value in range(1, 101):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var rows: Array = PlanetState.maze_rows(rng)
		check(rows.size() == 12 and str(rows[0]).length() == 16, "Labyrinth %d hat falsche Größe" % seed_value)
		var p := PlanetState.new()
		p.set_rows(rows)
		var saved := p.doors.duplicate()
		p.doors.clear()  # Luken lassen sich öffnen
		check(not p.find_path(Vector2i(0, 7), Vector2i(15, 7)).is_empty(), "Labyrinth %d nicht durchgängig" % seed_value)
		for t: Vector2i in p.pickups:
			check(not p.find_path(Vector2i(0, 7), t).is_empty(), "Labyrinth %d: Fundstück %s nicht erreichbar" % [seed_value, t])
		check(p.pickups.size() >= 1, "Labyrinth %d ohne Fundstück" % seed_value)
		p.doors = saved


func test_planet_blocks_weighted_and_one_more() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PlanetState.BLOCKS_PATH))
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hard := 0
	for i in 2000:
		if int(PlanetState.pick_block(data.middle, rng).get("weight", 1)) > 1:
			hard += 1
	check(hard > 800, "Fordernde Stücke zu selten: %d von 2000" % hard)
	var run := RunState.new(3, RunState.MODE_HUNT, BASE)
	run._start_away({"middle": 2}, "Test")
	check(int(run.away.middle) == 3, "Kein Stück mehr je Planet: %s" % run.away.middle)


func test_run_share_encodes_and_tracks_sent_logs() -> void:
	# Kurz bleibt lesbar, lang wird komprimiert; beides kommt unverändert zurück
	check(RunShare.encode("{\"a\":1}") == "{\"a\":1}", "Kurzes Protokoll wird verändert")
	var long := JSON.stringify({"entries": range(12000)})
	var packed := RunShare.encode(long)
	check(packed.begins_with(RunShare.GZ_PREFIX) and packed.length() < long.length(), "Langes Protokoll nicht komprimiert")
	check(RunShare.decode(packed) == long, "Komprimiertes Protokoll kommt nicht zurück")
	var value := RunShare.payload("{\"result\":\"verloren\"}", "0.3.31", "Windows")
	var data: Variant = JSON.parse_string(RunShare.decode(value))
	check(data is Dictionary and data.result == "verloren" and data.client.version == "0.3.31" and data.client.platform == "Windows",
		"Version und Plattform fehlen im geteilten Protokoll")
	check(RunShare.payload("kaputt", "1", "x") == "", "Unlesbares Protokoll wird gesendet")
	check(RunShare.body("a b&c").begins_with(RunShare.FIELD + "=") and not RunShare.body("a b&c").contains(" "), "Formularrumpf nicht kodiert")
	# Zustimmung: Ältere Protokolle bleiben privat, nur das genannte geht raus
	var old_share: Variant = Settings.get_value("share_logs")
	check(str(Settings.DEFAULTS["share_logs"]) == RunShare.ASK, "Teilen ist anfangs nicht auf „fragen“")
	RunLog.dir = "user://test_share_logs"
	DirAccess.make_dir_recursive_absolute(RunLog.dir)
	for f in DirAccess.get_files_at(RunLog.dir):
		DirAccess.remove_absolute(RunLog.dir.path_join(f))
	for n in ["run-2000-01-01T00-00-01.json", "run-2000-01-01T00-00-02.json"]:
		var f := FileAccess.open(RunLog.dir.path_join(n), FileAccess.WRITE)
		f.store_string("{}")
		f.close()
	var newest := RunLog.dir.path_join("run-2000-01-01T00-00-02.json")
	RunShare.set_consent(true, newest)
	var open := RunShare.pending()
	check(RunShare.enabled() and open.size() == 1 and open[0] == newest, "Nach Zustimmung falsche Protokolle offen: %s" % [RunShare.pending()])
	RunShare.mark_sent(newest)
	check(RunShare.pending().is_empty(), "Gesendetes Protokoll bleibt offen")
	RunShare.set_consent(false)
	check(not RunShare.enabled() and RunShare.asked(), "Ablehnen wird nicht gespeichert")
	for f in DirAccess.get_files_at(RunLog.dir):
		DirAccess.remove_absolute(RunLog.dir.path_join(f))
	RunLog.dir = RunLog.DIR
	Settings.set_value("share_logs", old_share)
	Loc.set_language("de")  # set_value wendet die Sprache aus den Einstellungen an


# --- Begegnungen, Verhandlungen, Gespräche ---


## Erster Kampfknoten ohne Elite, als aktueller Knoten (unbesucht, nicht geschafft).
func _at_battle_node(run: RunState) -> int:
	var elite := run.elite_ids()
	for n: Dictionary in run.map.nodes:
		if n.type == "kampf" and not elite.has(n.id):
			run.current = n.id
			return n.id
	return -1


func test_encounters_placed_on_empty_and_battle_nodes() -> void:
	var empty := 0
	var battle := 0
	for seed_value in 12:
		var run := RunState.new(seed_value, RunState.MODE_HUNT, BASE)
		var elite := run.elite_ids()
		check(not run.node_events.has(run.current), "Begegnung am Startknoten")
		for id: int in run.node_events:
			var n: Dictionary = run.map.node(id)
			var pool := str(run.events.get_event(run.node_events[id]).get("pool", ""))
			if n.type == "leer":
				check(pool == "begegnung", "Leeres System mit Ereignis aus Pool %s" % pool)
				empty += 1
			elif n.type == "kampf":
				check(pool == "verhandlung", "Kampfknoten mit Ereignis aus Pool %s" % pool)
				check(not elite.has(id), "Verhandlung an einem Elite-Knoten")
				battle += 1
	check(empty >= 6 and battle >= 6, "Zu wenige Begegnungen: %d leer, %d Kampf" % [empty, battle])


func test_encounter_opens_on_arrival_at_empty_node() -> void:
	var run: RunState
	var target := -1
	for seed_value in 20:
		run = RunState.new(seed_value, RunState.MODE_ENDLESS, BASE)
		for id: int in run.node_events:
			if run.map.node(id).type == "leer":
				target = id
		if target >= 0:
			break
	check(target >= 0, "Keine Begegnung auf der Karte")
	if target < 0:
		return
	run.visited.erase(target)
	run.current = target
	run._open_node_dialog()
	check(not run.dialog.is_empty() and str(run.dialog.get("ship", "")) != "", "Begegnung zeigt kein Schiff")
	check(not run.needs_battle(), "Begegnung im leeren System erzwingt einen Kampf")


func test_parley_shows_enemy_and_peace_skips_battle() -> void:
	var run := RunState.new(3, RunState.MODE_HUNT, BASE)
	var id := _at_battle_node(run)
	var enemy_ship := str(run.enemy_spec().ship).get_file().get_basename()
	run.fuel = 5
	run._open_event("v_tauschhandel")
	check(run.dialog.get("ship", "") == enemy_ship, "Verhandlung zeigt nicht den Gegner (%s statt %s)" % [run.dialog.get("ship", ""), enemy_ship])
	check(not run.needs_battle(), "Kampf beginnt, bevor die Verhandlung vorbei ist")
	check(run.choose(0), "Tausch nicht wählbar")  # 1 Treibstoff gegen Ersatzteile: Frieden
	check(run.dialog.choices[0].text == "Weiter", "Nach dem Frieden steht %s statt Weiter" % run.dialog.choices[0].text)
	run.choose(0)
	check(run.cleared.has(id) and not run.needs_battle(), "Frieden erspart den Kampf nicht")


func test_parley_failure_starts_node_battle() -> void:
	var run := RunState.new(3, RunState.MODE_HUNT, BASE)
	var id := _at_battle_node(run)
	run._open_event("v_wegezoll")
	var attack := -1
	for i in run.dialog.choices.size():
		if run.dialog.choices[i].text == "Angreifen":
			attack = i
	check(attack >= 0, "Option Angreifen fehlt")
	run.choose(attack)
	check(run.dialog.choices[0].text == "Kampf!", "Gescheiterte Verhandlung kündigt keinen Kampf an")
	run.choose(0)
	check(run.needs_battle() and not run.cleared.has(id) and not run.pending_battle.has(id),
		"Nach der Verhandlung kein normaler Kampf gegen den Gegner am Knoten")


func test_talk_shows_captain_for_own_lines() -> void:
	var run := RunState.new(3, RunState.MODE_HUNT, BASE)
	var captain := ""
	for m in run.ship.crew:
		if m.is_captain():
			captain = m.display_name.get_slice(" ", 0)
	run._open_event("piratenzoll")
	var talk: Array = run.dialog.get("talk", [])
	check(talk.size() == 3, "Gespräch hat %d Zeilen" % talk.size())
	if talk.size() == 3:
		check(not talk[0].own and talk[0].who == "Kutter-Kapitän", "Gegenseite falsch: %s" % talk[0].who)
		check(talk[1].own and talk[1].who == captain, "Eigene Zeile nicht beim Captain (%s)" % talk[1].who)
	var book := EventBook.load_default()
	check(book.validate().is_empty(), "Ereignisse: %s" % ", ".join(book.validate()))


func test_prolog_hazards_barely_hurt() -> void:
	var p := _prolog_planet()
	p.hurt_scale = PlanetState.PROLOG_HURT_SCALE
	p.calm = true
	var m: CrewMember = p.crew[0]
	var gas := Vector2i(-1, -1)
	for y in p.size.y:
		for x in p.size.x:
			if p.is_gas(Vector2i(x, y)) and gas.x < 0:
				gas = Vector2i(x, y)
	m.tile = gas
	m.home_tile = gas
	var before := m.hp
	for i in 50:  # 5 s im Gas
		p.update(0.1)
	check(before - m.hp <= PlanetState.GAS_DPS * 5.0 * PlanetState.PROLOG_HURT_SCALE + 0.01,
		"Gas im Prolog zu stark: %.1f LP in 5 s" % (before - m.hp))
	for cloud: Dictionary in p.clouds:
		check(p.cloud_offset(cloud) == Vector2.ZERO, "Gas treibt im Prolog")


func test_prolog_scout_holds_fire_until_target() -> void:
	var battle := Battle.new(ShipState.new(_layout()), _enemy_ship(), 1)
	battle.enemy_hold = true
	var hull := battle.player.hull
	for i in 300:  # 30 s
		battle.update(0.1)
	check(battle.player.hull == hull and battle.projectiles.is_empty(), "Späher schießt, obwohl er das Feuer hält")
	battle.enemy_hold = false
	var charged := false
	for i in 100:
		battle.update(0.1)
		for w in battle.enemy.weapons:
			charged = charged or w.charge > 0.0
	check(charged, "Gegnerwaffen laden nach der Freigabe nicht")


func test_sector_arrival_sometimes_meets_a_ship() -> void:
	var met := 0
	for seed_value in 12:
		var run := RunState.new(seed_value, RunState.MODE_HUNT, BASE)
		run.current = run.map.boss_id()
		run.finish_battle("sieg")
		run.fuel = 5
		check(run.leave_sector(), "Sektorsprung geht nicht")
		if not run.dialog.is_empty():
			met += 1
			check(run.events.get_event(run._ctx.id).get("pool", "") == "begegnung", "Ankunft öffnet kein Begegnungsereignis")
	check(met >= 2 and met <= 10, "Begegnung bei Sektorankunft in %d von 12 Runs" % met)

