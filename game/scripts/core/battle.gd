class_name Battle
extends RefCounted
## Raumkampf zwischen eigenem Schiff und einem Gegner. Reine Logik, keine Nodes.
##
## Ablauf eines Schusses: Eine geladene Waffe feuert auf ihren eigenen Zielraum (Spieler:
## je Waffe angetippt, Gegner: je Waffe zufällig ein Raum mit System). Das Geschoss fliegt FLIGHT_TIME Sekunden.
## Beim Einschlag wird entschieden: Ausweichen (Antrieb + besetztes Cockpit), sonst
## Schild (eine Schicht fällt; Waffen mit `pierce` durchschlagen so viele Schichten, ohne sie zu
## verbrauchen), sonst Treffer (Hülle immer, System, Feuer und Leck mit den
## Chancen der Waffe, siehe ShipState.take_hit).
##
## Alles, was die Darstellung animieren soll, landet in `events`:
## - fire, miss, shield, hit: from_player (Spieler hat geschossen), projectile, room
## - repaired, destroyed: own_ship (betrifft das Schiff des Spielers)
## - target: weapon, room (Zielwechsel einer Spielerwaffe)
## - fire_started, extinguished, breach, breach_fixed, crew_died: own_ship, tile, room
## - intruder_died (Enterer gefallen), door_broken (Tür aufgebrochen): own_ship, tile, room
## - enemy_flee: Gegner lädt den Sprungantrieb (er will fliehen); enemy_jumped: er ist weg
## Kampfende: Hülle auf 0 (destroyed mit reason "hull") oder eigene Besatzung tot ("crew").
## Ist die ganze Gegner-Crew an Bord tot, ist er gekapert (outcome "gekapert", Ereignis captured);
## Jäger und Bosse sprengen sich dann selbst (siehe Boarding).
## Entern (Enterkommandos, eigener Teleporter, Kaperung): siehe Boarding (`boarding`), dessen
## Ereignisse hier mit ausgegeben werden; dazu sabotage, bot_destroyed (own_ship, tile, room) und
## away_lost (names: eigene Leute, die beim Kampfende drüben waren).
##
## Für den Gegner gelten dieselben Regeln wie für den Spieler: Sein Sprungantrieb lädt nur mit
## Energie im Antrieb und besetztem Cockpit. Er lädt aber erst, wenn er fliehen will: Fällt seine
## Hülle auf FLEE_HULL oder darunter, entscheidet er sich einmal mit FLEE_CHANCE zur Flucht.
## Wer ihn halten will, trifft Antrieb oder Cockpit oder schaltet den Piloten aus; ist der Antrieb
## geladen, springt er weg (outcome "gegner_entkommen", keine Beute). Boss und Jäger fliehen nie.

const FLIGHT_TIME := 0.9
## Abstand zwischen den Schüssen einer Salve.
const SALVO_GAP := 0.18
## Gegner wählt nach so vielen Sekunden frühestens ein neues Ziel.
const ENEMY_RETARGET := 6.0
## Anteil der Hülle, ab dem der Gegner an Flucht denkt, und die Chance, dass er es tut.
const FLEE_HULL := 0.25
const FLEE_CHANCE := 0.35

var player: ShipState
var enemy: ShipState
var projectiles: Array[Dictionary] = []
var events: Array[Dictionary] = []
## "" solange gekämpft wird, sonst "sieg", "gekapert", "niederlage", "entkommen" (Fluchtsprung)
## oder "gegner_entkommen" (der Gegner ist weggesprungen).
var outcome := ""
## Entern, Teleporter und Kaperung.
var boarding: Boarding
## Eigener Kniff des Bosses (null bei normalen Gegnern), siehe BossMechanic.
var boss: BossMechanic
## Darf der Gegner fliehen? (nicht Boss und Jäger)
var enemy_may_flee := true
## Fluchtschwelle und -chance; ship_screen.gd setzt sie aus RunState (Sektor, Schwierigkeit).
var flee_hull := FLEE_HULL
var flee_chance := FLEE_CHANCE
## Gegner hat sich zur Flucht entschieden und lädt den Sprungantrieb.
var enemy_fleeing := false
## Gegner hält das Feuer, seine Waffen laden nicht (Prolog: bis du ein Ziel gewählt hast, damit
## beim Lesen der Hinweise niemand getroffen wird).
var enemy_hold := false
var _flee_decided := false

var _rng := RandomNumberGenerator.new()
var _enemy_retarget := 0.0
var _id_counter := 0


func _init(p_player: ShipState, p_enemy: ShipState, rng_seed := 0) -> void:
	player = p_player
	enemy = p_enemy
	player.in_combat = true
	enemy.in_combat = true
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	player.rng.seed = _rng.randi()
	enemy.rng.seed = _rng.randi()
	boarding = Boarding.new(player, enemy, _rng.randi())


## Boss-Kniff einrichten (data/enemies.json: boss.list[].mechanic); leer = keiner.
func setup_boss(mechanic: Dictionary) -> void:
	boss = BossMechanic.new(self, mechanic, _rng.randi()) if not mechanic.is_empty() else null


## Zusätzlicher Gegnerschuss ohne eigene Waffe (Jäger-Drohne der Hornisse): weapon = -1.
func add_enemy_shot(room: int, damage: int) -> void:
	if room < 0 or outcome != "":
		return
	_id_counter += 1
	projectiles.append({"id": _id_counter, "player": false, "weapon": -1, "damage": damage, "room": room,
		"delay": 0.0, "time": 0.0, "duration": FLIGHT_TIME, "fired": false})


## Ziel einer einzelnen Spielerwaffe; -1 hebt das Ziel auf (Waffe hält das Feuer).
func set_weapon_target(weapon_idx: int, room_idx: int) -> void:
	if weapon_idx < 0 or weapon_idx >= player.weapons.size():
		return
	player.weapons[weapon_idx].target = room_idx
	_emit({"type": "target", "weapon": weapon_idx, "room": room_idx})


## Alle Spielerwaffen auf denselben Raum.
func set_all_targets(room_idx: int) -> void:
	for i in player.weapons.size():
		set_weapon_target(i, room_idx)


## Fluchtsprung des Spielers. Falsch, wenn der Antrieb noch nicht geladen ist.
func player_jump() -> bool:
	if outcome != "" or not player.jump_ready():
		return false
	outcome = "entkommen"
	projectiles.clear()
	_emit({"type": "jumped"})
	_finish_boarding()
	return true


## Gegner-Flucht: Entscheidung bei wenig Hülle, Laden nach denselben Regeln wie beim Spieler.
func _enemy_flight() -> void:
	if not enemy_fleeing:
		enemy.jump_charge = 0.0  # ohne Fluchtabsicht lädt er nicht
		if enemy_may_flee and not _flee_decided and enemy.max_hull > 0 \
				and float(enemy.hull) / enemy.max_hull <= flee_hull and not enemy.is_destroyed():
			_flee_decided = true
			if _rng.randf() < flee_chance:
				enemy_fleeing = true
				_emit({"type": "enemy_flee"})
		return
	if enemy.jump_ready() and not enemy.is_destroyed() and not enemy.is_crew_dead():
		outcome = "gegner_entkommen"
		projectiles.clear()
		_emit({"type": "enemy_jumped"})
		_finish_boarding()


func player_has_target() -> bool:
	for w in player.weapons:
		if w.target >= 0:
			return true
	return false


func update(delta: float) -> void:
	if outcome != "":
		return
	player.update(delta)
	enemy.update(delta)
	boarding.update(delta)
	_collect_ship_events(player, true)
	_collect_ship_events(enemy, false)
	_collect_boarding_events()
	_enemy_ai(delta)
	var enemy_crewless := enemy.is_crew_dead()  # Selbstzerstörung läuft: niemand bedient mehr etwas
	if boss and not enemy_crewless:
		boss.update(delta)
	_enemy_flight()
	if outcome != "":
		return
	if not (boss and boss.blocks_player_fire()):
		_fire_ready(player, true)
	if enemy_hold:
		for w in enemy.weapons:
			w.charge = 0.0
	elif not enemy_crewless:
		_fire_ready(enemy, false)
	_move_projectiles(delta)
	if enemy.is_destroyed():
		outcome = "sieg"
		_emit({"type": "destroyed", "own_ship": false, "reason": "hull"})
	elif boarding.captured and boarding.self_destruct < 0.0:
		outcome = "gekapert"
		_emit({"type": "captured"})
		_emit({"type": "destroyed", "own_ship": false, "reason": "crew"})
	elif player.is_destroyed() or player.is_crew_dead():
		outcome = "niederlage"
		_emit({"type": "destroyed", "own_ship": true, "reason": "hull" if player.is_destroyed() else "crew"})
	if outcome != "":
		_finish_boarding()


## Kampfende fürs Entern: Leute drüben zurück (Kaperung) oder verloren, Enterer ergeben sich.
func _finish_boarding() -> void:
	var lost := boarding.on_battle_end(outcome)
	_collect_boarding_events()
	if not lost.is_empty():
		_emit({"type": "away_lost", "names": lost})


## Eigene Leute hinüberbeamen (Teleporter): die gewählten (`picked`, leer = alle) aus dem
## Teleporterraum, bis zur Kapazität.
func beam_over(room_idx: int, picked: Array = []) -> int:
	if outcome != "" or target_cloaked():
		return 0
	var n := boarding.beam_over(room_idx, picked)
	_collect_boarding_events()
	return n


## Der Boss ist getarnt: weder Waffen noch Teleporter finden ein Ziel.
func target_cloaked() -> bool:
	return boss != null and boss.blocks_player_fire()


## Befehl an eine eigene Person auf dem Gegnerschiff: in diesen Raum gehen und dort bleiben.
func order_away(member: CrewMember, room_idx: int) -> bool:
	return outcome == "" and boarding.order_away(member, room_idx)


func beam_back() -> int:
	if outcome != "":
		return 0
	var n := boarding.beam_back()
	_collect_boarding_events()
	return n


func _collect_boarding_events() -> void:
	for e in boarding.take_events():
		_emit(e)


## Holt alle Ereignisse ab und leert die Liste.
func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func _emit(event: Dictionary) -> void:
	events.append(event)


func _collect_ship_events(ship: ShipState, is_player: bool) -> void:
	for e in ship.events:
		e["own_ship"] = is_player
		_emit(e)
	ship.events.clear()


func _fire_ready(ship: ShipState, is_player: bool) -> void:
	for i in ship.weapons.size():
		var weapon := ship.weapons[i]
		var target_room := weapon.target
		if target_room < 0 or not weapon.is_ready():
			continue
		weapon.charge = 0.0
		for shot in weapon.shots:
			_id_counter += 1
			projectiles.append({
				"id": _id_counter,
				"player": is_player,  # vom Spieler abgefeuert
				"weapon": i,
				"damage": weapon.damage,
				"room": target_room,
				"delay": shot * SALVO_GAP,
				"time": 0.0,
				"duration": FLIGHT_TIME,
				"fired": false,
			})


func _move_projectiles(delta: float) -> void:
	var landed: Array[Dictionary] = []
	for p in projectiles:
		if p.delay > 0.0:
			p.delay -= delta
			continue
		if not p.fired:
			p.fired = true
			_emit({"type": "fire", "from_player": p.player, "weapon": p.weapon, "projectile": p.id, "room": p.room})
		p.time += delta
		if p.time >= p.duration:
			landed.append(p)
	for p in landed:
		projectiles.erase(p)
		_resolve(p)


func _resolve(p: Dictionary) -> void:
	var defender := enemy if p.player else player
	var attacker := player if p.player else enemy
	var weapon: Weapon = attacker.weapons[p.weapon] if p.weapon >= 0 and p.weapon < attacker.weapons.size() else null
	var pierce := weapon.pierce if weapon else 0
	var event := {"projectile": p.id, "from_player": p.player, "room": p.room, "damage": p.damage}
	var evade := defender.evasion() + (boss.evasion_bonus() if boss and p.player else 0.0)
	if _rng.randf() < evade:
		event["type"] = "miss"
	elif defender.shield_layers > pierce:
		defender.shield_layers -= 1
		defender.shield_progress = 0.0
		event["type"] = "shield"
	else:
		event["type"] = "hit"
		event["pierced"] = pierce > 0 and defender.shield_layers > 0
		event["system_damage"] = defender.take_hit(p.room, p.damage, weapon)
		if boss and p.player:
			boss.on_hit(p.room, p.damage, int(event["system_damage"]))
	_emit(event)


## Gegner: Ziel alle paar Sekunden neu wählen, Crew repariert Schäden und kehrt
## danach an ihre Konsole zurück.
func _enemy_ai(delta: float) -> void:
	_enemy_retarget -= delta
	var untargeted := enemy.weapons.any(func(w: Weapon) -> bool: return w.target < 0)
	if untargeted or (_enemy_retarget <= 0.0 and _no_enemy_shots_pending()):
		var rooms := []
		for i in player.layout.rooms.size():
			if player.systems.has(player.layout.rooms[i].system):
				rooms.append(i)
		for w in enemy.weapons:
			w.target = rooms[_rng.randi() % rooms.size()] if not rooms.is_empty() else -1
		_enemy_retarget = ENEMY_RETARGET
	_enemy_crew()


func _no_enemy_shots_pending() -> bool:
	for p in projectiles:
		if not p.player:
			return false
	return true


## Wichtigster Einsatzort für die Gegner-Crew: Feuer, dann Hüllenbruch, dann Systemschaden.
func _enemy_trouble_room() -> int:
	for t: Vector2i in enemy.fires:
		return enemy.layout.room_index_at(t)
	for t: Vector2i in enemy.breaches:
		return enemy.layout.room_index_at(t)
	for sys: ShipSystem in enemy.systems.values():
		if sys.damage > 0:
			return enemy.layout.room_of_system(sys.id)
	return -1


## Raum von Antrieb oder Cockpit, falls beschädigt; sonst -1.
func _enemy_jump_damage_room() -> int:
	for id in ["antrieb", "cockpit"]:
		var sys: ShipSystem = enemy.systems.get(id)
		if sys and sys.damage > 0:
			return enemy.layout.room_of_system(id)
	return -1


func _enemy_crew() -> void:
	var damaged := _enemy_trouble_room()
	# Die Person an der unwichtigsten Konsole (letzte im Crew-Array) repariert.
	if enemy.crew.is_empty():
		return
	if not enemy.intruders.is_empty():
		_enemy_defend()
		return
	# Nach einem Nahkampf zurück an die eigenen Plätze (die Person für Reparaturen regelt der Rest).
	for i in enemy.crew.size() - 1:
		var member := enemy.crew[i]
		if not member.is_moving() and member.home_tile != Vector2i(-1, -1) and member.tile != member.home_tile \
				and not (enemy_fleeing and i == 0):
			enemy.order_move_to_tile(member, member.home_tile)
	# Auf der Flucht muss jemand ins Cockpit. Ist nur noch eine Person übrig, repariert
	# sie nur Antrieb und Cockpit (was den Sprung bremst) und steuert sonst; beide Befehle
	# gleichzeitig würden sich jeden Tick überschreiben und sie pendelt im Cockpit.
	if enemy_fleeing and enemy.crew.size() == 1:
		damaged = _enemy_jump_damage_room()
	if enemy_fleeing and (enemy.crew.size() > 1 or damaged < 0):
		_enemy_pilot()
	var engineer: CrewMember = enemy.crew.back()
	if engineer.is_moving():
		return
	var here := enemy.layout.room_index_at(engineer.tile)
	if damaged >= 0 and here != damaged:
		enemy.order_move(engineer, damaged)
	elif damaged < 0 and engineer.home_tile != Vector2i(-1, -1) and engineer.tile != engineer.home_tile:
		enemy.order_move_to_tile(engineer, engineer.home_tile)


## Enterer an Bord des Gegners: Alle außer der Person im Cockpit laufen zum ersten Enterer und
## kämpfen (die wartenden Enterer des Gegners auch); danach kehren sie an ihre Plätze zurück.
func _enemy_defend() -> void:
	var target := enemy.layout.room_index_at(enemy.intruders[0].current_tile())
	if target < 0:
		return
	var pilot := enemy.operator_of_system("cockpit")
	for member in enemy.crew:
		if member.is_moving() or enemy.is_fighting(member) or (member == pilot and enemy.crew.size() > 1):
			continue
		if enemy.layout.room_index_at(member.tile) != target:
			enemy.order_move(member, target)


## Auf der Flucht: Ist das Cockpit leer (Pilot tot oder unterwegs), geht jemand hin.
func _enemy_pilot() -> void:
	var room := enemy.layout.room_of_system("cockpit")
	var console: Variant = enemy.layout.console_of(room) if room >= 0 else null
	if console == null or enemy.operator_of_system("cockpit") != null:
		return
	for member in enemy.crew:
		if member.destination() == console:
			return  # schon unterwegs
	var pilot: CrewMember = enemy.crew[0]
	pilot.home_tile = console
	enemy.order_move_to_tile(pilot, console, true)
