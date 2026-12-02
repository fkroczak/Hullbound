class_name BossMechanic
extends RefCounted
## Eigener Kniff eines Bosses (data/enemies.json: boss.list[].mechanic). Reine Logik, keine Nodes.
## Battle ruft `update` jeden Tick auf, fragt `blocks_player_fire` und `evasion_bonus` ab und meldet
## Treffer am Boss über `on_hit`. Ereignisse landen in Battle.events:
## - boss_phase (text, phase): Rotzahn wechselt die Bewaffnung
## - cloak (on): Schleier tarnt sich bzw. taucht wieder auf
## - drone_launched (count), drone_gone, hangar_down, hangar_up: Hornisse und ihre Jäger-Drohnen
## - fold (first): Das Flaggschiff faltet sich (Schilde voll, Systeme in anderen Räumen)
##
## Arten:
## - phasen: Fällt die Hülle auf `at` (Anteil) oder darunter, ersetzen `weapons` die Bewaffnung.
## - tarnung: alle `interval` s für `duration` s getarnt: Spielerwaffen halten das Feuer, Schüsse,
##   die in der Zeit einschlagen, weichen mit `evasion` zusätzlich aus.
## - traeger: alle `interval` s (zuerst nach `first`) startet eine Jäger-Drohne, solange der Hangar
##   heil ist; höchstens `max_drones` zugleich. Der Hangar ist ein System im Raum `room` mit
##   `hangar_hp` Balken (HANGAR, passiv wie der Reaktor): Jeder Spielertreffer dort kostet so viele
##   Balken, wie die Waffe Schaden macht. Der Hangar steuert die Drohnen: Sind alle Balken zerstört,
##   fallen auch die Drohnen in der Luft sofort aus und es starten keine neuen mehr (hangar_down,
##   `drones` = Zahl der abgeschalteten). Die Gegner-Crew repariert ihn wie jedes System; erst wenn
##   er wieder ganz heil ist, geht es weiter (hangar_up). Auch Sabotage durch eigene Enterer trifft ihn.
##   Eine Drohne schießt `drone.shots` Mal im Abstand `drone.gap` (Schaden `drone.damage`), dann
##   kehrt sie um.
## - faltkern: Bei `at` (Anteil der Hülle) faltet sich das Schiff: Schilde sofort voll, Systeme und
##   Crew-Plätze werden neu auf die Räume verteilt (die Ziele des Spielers zeigen danach auf andere
##   Systeme). Danach alle `refold` s erneut (ohne Schildbonus).

const PHASES := "phasen"
const CLOAK := "tarnung"
const CARRIER := "traeger"
const FOLD := "faltkern"
## System-ID des Hangars (Hornisse).
const HANGAR := "hangar"

var kind := ""
var config: Dictionary = {}
## phasen: Anzahl der erreichten Phasen (0 = Startbewaffnung). faltkern: 0 oder 1 (Phase 2).
var phase := 0
var cloaked := false
## Drohnen in der Luft: [{shots, timer}]
var drones: Array[Dictionary] = []
## Hangar zerstört (alle Drohnen aus, keine neuen), bis die Gegner-Crew ihn ganz repariert hat.
var hangar_down := false

var _battle: Battle
var _timer := 0.0
var _rng := RandomNumberGenerator.new()


func _init(battle: Battle, mechanic: Dictionary, rng_seed := 0) -> void:
	_battle = battle
	config = mechanic
	kind = str(mechanic.get("type", ""))
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	match kind:
		CLOAK:
			_timer = float(config.get("interval", 25.0))
		CARRIER:
			_timer = float(config.get("first", config.get("interval", 30.0)))
			_install_hangar()
		FOLD:
			_timer = -1.0


func update(delta: float) -> void:
	match kind:
		PHASES:
			_update_phases()
		CLOAK:
			_update_cloak(delta)
		CARRIER:
			_update_carrier(delta)
		FOLD:
			_update_fold(delta)


## Getarnt: Die Spielerwaffen halten das Feuer (sie bleiben geladen).
func blocks_player_fire() -> bool:
	return cloaked


## Zusätzliches Ausweichen des Bosses für einen Schuss, der jetzt einschlägt.
func evasion_bonus() -> float:
	return float(config.get("evasion", 0.6)) if cloaked else 0.0


## Ein Spielerschuss hat den Boss in Raum `room` getroffen; `dealt` ist der Systemschaden, den
## der Treffer dort schon angerichtet hat (ShipState.take_hit). Im Hangar zählt jeder Treffer voll.
func on_hit(room: int, damage: int, dealt := 0) -> void:
	if kind != CARRIER or room < 0 or room != hangar_room():
		return
	var sys := hangar()
	if sys and damage > dealt:
		sys.apply_damage(damage - dealt)
		sys.repair_progress = 0.0
	_check_hangar()


## Hangar als System (nur Hornisse), sonst null.
func hangar() -> ShipSystem:
	return _battle.enemy.get_system(HANGAR) if kind == CARRIER else null


## Hangar ins Gegnerschiff einbauen: Raum `room` bekommt das System HANGAR mit `hangar_hp` Balken.
func _install_hangar() -> void:
	var enemy := _battle.enemy
	var room := hangar_room()
	if room < 0 or enemy.systems.has(HANGAR):
		return
	enemy.layout.rooms[room].system = HANGAR
	enemy.systems[HANGAR] = ShipSystem.new(HANGAR, int(config.get("hangar_hp", 3)))


## Fällt der Hangar aus, verlieren alle Drohnen die Steuerung; wieder an ist er erst ganz repariert.
func _check_hangar() -> void:
	var sys := hangar()
	if sys == null:
		return
	if not hangar_down and sys.usable() <= 0:
		hangar_down = true
		var lost := drones.size()
		drones.clear()
		_battle._emit({"type": "hangar_down", "room": hangar_room(), "drones": lost})
	elif hangar_down and sys.damage <= 0:
		hangar_down = false
		_timer = float(config.get("first", 12.0))  # nach der Reparatur erst wieder anlaufen
		_battle._emit({"type": "hangar_up", "room": hangar_room()})


## Raum des Hangars (Hornisse) oder -1.
func hangar_room() -> int:
	if kind != CARRIER:
		return -1
	return _battle.enemy.layout.room_index_by_id(str(config.get("room", "hangar")))


func _hull_ratio() -> float:
	var e := _battle.enemy
	return float(e.hull) / e.max_hull if e.max_hull > 0 else 1.0


# --- Rotzahn: Phasen mit Waffenwechsel ---


func _update_phases() -> void:
	var phases: Array = config.get("phases", [])
	if phase >= phases.size():
		return
	var next: Dictionary = phases[phase]
	if _hull_ratio() > float(next.get("at", 0.0)) or _battle.enemy.is_destroyed():
		return
	phase += 1
	set_weapons(_battle.enemy, next.get("weapons", []))
	_battle._emit({"type": "boss_phase", "phase": phase, "text": str(next.get("text", ""))})


## Ersetzt die Bewaffnung; Waffensystem und Reaktor wachsen mit, damit alles Energie hat. Die neuen
## Waffen sind halb geladen, damit die Phase sofort spürbar ist.
static func set_weapons(ship: ShipState, ids: Array) -> void:
	var old_cost := 0
	for w in ship.weapons:
		old_cost += w.cost
	var fresh: Array[Weapon] = []
	var cost := 0
	for id: Variant in ids:
		if not Weapon.known(str(id)):
			continue
		var w := Weapon.create(str(id))
		w.wanted = true
		w.charge = w.charge_time * 0.5
		fresh.append(w)
		cost += w.cost
	if fresh.is_empty():
		return
	ship.weapons.clear()
	ship.weapons.append_array(fresh)
	var sys := ship.get_system("waffen")
	if sys and sys.capacity < cost:
		sys.capacity = cost
	var reactor := ship.get_system("reaktor")
	if reactor and cost > old_cost:
		reactor.capacity += cost - old_cost
	ship._rebalance()


# --- Schleier: Tarnung ---


func _update_cloak(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	cloaked = not cloaked
	_timer = float(config.get("duration", 6.0)) if cloaked else float(config.get("interval", 25.0))
	_battle._emit({"type": "cloak", "on": cloaked})


# --- Hornisse: Jäger-Drohnen aus dem Hangar ---


func _update_carrier(delta: float) -> void:
	_check_hangar()
	var drone_cfg: Dictionary = config.get("drone", {})
	for d in drones.duplicate():
		d.timer -= delta
		if d.timer > 0.0:
			continue
		_battle.add_enemy_shot(_random_player_system_room(), int(drone_cfg.get("damage", 1)))
		d.shots -= 1
		d.timer = float(drone_cfg.get("gap", 4.5))
		if d.shots <= 0:
			drones.erase(d)
			_battle._emit({"type": "drone_gone"})
	if hangar_down:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = float(config.get("interval", 30.0))
	if drones.size() >= int(config.get("max_drones", 2)):
		return
	drones.append({"shots": int(drone_cfg.get("shots", 4)), "timer": 1.5})
	_battle._emit({"type": "drone_launched", "count": drones.size(), "room": hangar_room()})


func _random_player_system_room() -> int:
	var player := _battle.player
	var rooms: Array[int] = []
	for i in player.layout.rooms.size():
		if player.systems.has(player.layout.rooms[i].system):
			rooms.append(i)
	return rooms[_rng.randi() % rooms.size()] if not rooms.is_empty() else -1


# --- Flaggschiff: Faltkern ---


func _update_fold(delta: float) -> void:
	if phase == 0:
		if _hull_ratio() <= float(config.get("at", 0.5)) and not _battle.enemy.is_destroyed():
			phase = 1
			fold(true)
			_timer = float(config.get("refold", 20.0))
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = float(config.get("refold", 20.0))
		fold(false)


## Faltet das Schiff: Systeme wechseln die Räume, die Crew läuft zu ihren neuen Konsolen.
## `first`: die erste Faltung füllt außerdem die Schilde.
func fold(first: bool) -> void:
	var enemy := _battle.enemy
	var layout := enemy.layout
	var homes := {}  # Crew -> System an ihrem bisherigen Platz
	for member in enemy.crew:
		if member.home_tile == Vector2i(-1, -1):
			continue
		var room := layout.room_index_at(member.home_tile)
		if room >= 0 and layout.rooms[room].system != "":
			homes[member] = layout.rooms[room].system
	layout.shuffle_systems(_rng)
	for member: CrewMember in homes:
		var room := layout.room_of_system(homes[member])
		var console: Variant = layout.console_of(room) if room >= 0 else null
		if console != null:
			member.home_tile = console
			enemy.order_move_to_tile(member, console)
	if first:
		enemy.shield_layers = enemy.max_shield_layers()
		enemy.shield_progress = 0.0
	_battle._emit({"type": "fold", "first": first})
