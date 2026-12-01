class_name Boarding
extends RefCounted
## Entern im Kampf (Entern Schritte 2–4). Reine Logik, gehört zu einem Battle.
##
## Gegner-Enterkommandos: Ein Gegner mit `boarding` (siehe RunState.create_enemy) hat einen
## Teleporterraum und zusätzliche Leute (`boarders`), die dort warten. Sein Teleporter lädt in
## ENEMY_CHARGE_TIME Sekunden; dann wird ein Raum mit System auf dem Spielerschiff gewählt
## (bevorzugt Waffen, Schilde, Reaktor), der WARNING_TIME Sekunden lang blinkt (Ereignis
## boarding_warning, die Darstellung pausiert mit Auto-Pause). Danach beamen bis zu `party` Leute
## hinüber (boarded). Es kommt erst ein neues Kommando, wenn das vorige an Bord tot ist, und
## höchstens `waves` Kommandos je Kampf. Ist der Teleporter beschädigt, bleiben weitere aus.
## Teilerfolg: Hat ein Kommando RETURN_AFTER_SABOTAGE Systemstufen sabotiert, beamt es zurück
## (boarders_returned), solange der Teleporter des Gegners heil ist. Zurück an Bord stehen die Leute
## wieder für ein weiteres Kommando bereit, falls noch Wellen übrig sind.
##
## Eigener Teleporter: Die Energie bestimmt die Ladezeit (CHARGE_TIME je Energiebalken, mehr Energie =
## kürzere Ladezeit), die heilen Balken bestimmen, wie viele mitkommen (CAPACITY). Ohne Energie lädt
## er nicht. beam_over schickt die gewählten Leute aus dem Teleporterraum (ohne Auswahl alle, höchstens
## die Kapazität) in einen Raum des Gegners. Drüben handeln sie selbst (ShipState._intruder_ai:
## kämpfen, sabotieren, weiterziehen), außer der Spieler schickt sie in einen Raum (order_away): Dort
## bleiben sie, kämpfen und sabotieren. beam_back holt alle auf einmal zurück, sobald der Teleporter
## wieder geladen ist. Fällt die
## Gegnerhülle auf LOW_HULL_WARN oder darunter, während Leute drüben sind, kommt eine Warnung
## (away_danger). Wird das Schiff zerstört oder flieht man, sind die Leute drüben verloren.
##
## Kaperung: Ist die ganze Crew an Bord des Gegners tot (ohne seine Enterer auf dem eigenen Schiff),
## ist er gekapert (Battle.outcome "gekapert"). Jäger und Bosse (`self_destruct`) sprengen sich
## dann nach SELF_DESTRUCT_TIME Sekunden selbst (Ereignis self_destruct, dann Sieg).
##
## Ereignisse (über Battle.events): boarding_warning (room), boarded (room, count), beamed
## (to_enemy, count), away_died (name), away_danger, self_destruct (time), intruders_surrender (count).

const WARNING_TIME := 2.0
const ENEMY_CHARGE_TIME := 18.0
const SELF_DESTRUCT_TIME := 10.0
const LOW_HULL_WARN := 0.25
## Personen je heilem Balken (Index = Balken) und Ladezeit in Sekunden je Energiebalken.
const CAPACITY := [0, 2, 3, 4]
const CHARGE_TIME := [0.0, 22.0, 15.0, 9.0]
## Ziele der Enterkommandos, wichtigste zuerst.
const TARGETS := ["waffen", "schilde", "reaktor"]
## Nach so vielen sabotierten Systemstufen beamt ein Enterkommando zurück (Teilerfolg).
const RETURN_AFTER_SABOTAGE := 3

var player: ShipState
var enemy: ShipState
var events: Array[Dictionary] = []
## Ladestand des eigenen Teleporters (0..1).
var charge := 1.0
## Ladestand des gegnerischen Teleporters (0..1).
var enemy_charge := 0.0
## Laufende Vorwarnung: {room, time, members} oder leer.
var warning: Dictionary = {}
var waves_sent := 0
## Gekapert (ganze Crew an Bord tot).
var captured := false
## Sekunden bis zur Selbstzerstörung, < 0 = keine.
var self_destruct := -1.0
## Teleporter des Gegners wurde in diesem Kampf getroffen.
var enemy_teleporter_broken := false
var _danger_warned := false
## Stand von ShipState.intruder_sabotage, als das laufende Kommando an Bord kam.
var _wave_sabotage_start := 0
var _rng := RandomNumberGenerator.new()


func _init(p_player: ShipState, p_enemy: ShipState, rng_seed := 0) -> void:
	player = p_player
	enemy = p_enemy
	_rng.seed = rng_seed if rng_seed != 0 else randi()


## Energie im eigenen Teleporter (0 = keiner oder ohne Energie); bestimmt die Ladezeit.
func level() -> int:
	return mini(player.level("teleporter"), CHARGE_TIME.size() - 1)


## Wie viele auf einmal hinüberkommen: nach heilen Balken (nicht nach Energie).
func capacity() -> int:
	var sys := player.get_system("teleporter")
	return CAPACITY[clampi(sys.usable(), 0, CAPACITY.size() - 1)] if sys else 0


## Ladezeit bei der aktuellen Energie (0 ohne Energie).
func charge_time() -> float:
	return CHARGE_TIME[level()]


func ready() -> bool:
	return level() > 0 and charge >= 1.0


## Kann jetzt jemand hinüberbeamen? Teleporter geladen, Gegner da, jemand im Teleporterraum.
func can_beam_over() -> bool:
	return ready() and not enemy.is_destroyed() and self_destruct < 0.0 and not player.crew_in_teleporter().is_empty()


func can_beam_back() -> bool:
	return ready() and not player.away.is_empty()


## Wer beim nächsten Hinüberbeamen mitkommt: aus `picked` nur, wer im Teleporterraum steht (leer =
## alle dort), höchstens die Kapazität.
func beam_party(picked: Array = []) -> Array[CrewMember]:
	var out: Array[CrewMember] = []
	for member in player.crew_in_teleporter():
		if out.size() < capacity() and (picked.is_empty() or picked.has(member)):
			out.append(member)
	return out


## Schickt die gewählten Leute (`picked`, leer = alle im Teleporterraum, bis zur Kapazität) in den
## Gegnerraum `room`. Liefert die Zahl.
func beam_over(room: int, picked: Array = []) -> int:
	if not can_beam_over() or room < 0 or room >= enemy.layout.rooms.size():
		return 0
	var count := 0
	for member in beam_party(picked):
		if count >= capacity():
			break
		player.release(member)
		if enemy.receive_boarder(member, room):
			count += 1
		else:
			player.receive_crew(member)  # kein Platz drüben: bleibt hier
	if count > 0:
		charge = 0.0
		_danger_warned = false
		_emit({"type": "beamed", "to_enemy": true, "count": count, "room": room})
	return count


## Holt alle eigenen Leute vom Gegnerschiff zurück. Liefert die Zahl.
func beam_back() -> int:
	if not can_beam_back():
		return 0
	var count := 0
	for member: CrewMember in player.away.duplicate():
		enemy.release(member)
		if player.receive_crew(member):
			count += 1
	charge = 0.0
	_emit({"type": "beamed", "to_enemy": false, "count": count})
	return count


## Befehl an eine eigene Person drüben: in den Gegnerraum `room` gehen und dort bleiben.
func order_away(member: CrewMember, room: int) -> bool:
	if not player.away.has(member) or not enemy.intruders.has(member):
		return false
	return enemy.hold_intruder(member, room)


func update(delta: float) -> void:
	enemy_teleporter_ok()  # Treffer am Teleporter sofort vermerken, auch wenn die Crew ihn gleich repariert
	if level() > 0:
		charge = minf(charge + delta / charge_time(), 1.0)
	_away_deaths()
	_enemy_boarding(delta)
	_recall_boarders()
	_check_capture(delta)
	if not player.away.is_empty() and not _danger_warned and enemy.max_hull > 0 \
			and float(enemy.hull) / enemy.max_hull <= LOW_HULL_WARN:
		_danger_warned = true
		_emit({"type": "away_danger"})


## Gefallene eigene Leute drüben aus `away` streichen.
func _away_deaths() -> void:
	for member: CrewMember in player.away.duplicate():
		if member.hp <= 0.0 or not enemy.intruders.has(member):
			player.away.erase(member)
			player.death_causes[member.display_name] = "drueben"
			_emit({"type": "away_died", "name": member.display_name})


## Leute des Gegners, die noch für ein Enterkommando bereitstehen.
func spare_boarders() -> Array[CrewMember]:
	var out: Array[CrewMember] = []
	for member: CrewMember in enemy.boarders:
		if enemy.crew.has(member) and member.hp > 0.0:
			out.append(member)
	return out


## Der Teleporter des Gegners funktioniert. Einmal getroffen, bleibt er für diesen Kampf aus
## (auch wenn die Crew ihn repariert): So lohnt sich ein gezielter Treffer.
func enemy_teleporter_ok() -> bool:
	var sys := enemy.get_system("teleporter")
	if sys != null and sys.damage > 0:
		enemy_teleporter_broken = true
	return sys != null and sys.capacity > 0 and not enemy_teleporter_broken


func _enemy_boarding(delta: float) -> void:
	if not warning.is_empty():
		warning.time -= delta
		if warning.time > 0.0:
			return
		var room: int = warning.room
		var count := 0
		if enemy_teleporter_ok() and not enemy.is_destroyed():
			for member: CrewMember in warning.members:
				if not enemy.crew.has(member) or member.hp <= 0.0:
					continue
				enemy.crew.erase(member)
				enemy.boarders.erase(member)
				if player.receive_boarder(member, room):
					count += 1
		warning = {}
		enemy_charge = 0.0
		if count > 0:
			waves_sent += 1
			_wave_sabotage_start = player.intruder_sabotage
			_emit({"type": "boarded", "room": room, "count": count, "own_ship": true})
		return
	if enemy.boarding.is_empty() or waves_sent >= int(enemy.boarding.get("waves", 1)) or captured:
		return
	if not player.intruders.is_empty() or not enemy_teleporter_ok():
		return
	var spare := spare_boarders()
	if spare.is_empty():
		return
	enemy_charge = minf(enemy_charge + delta / ENEMY_CHARGE_TIME, 1.0)
	if enemy_charge < 1.0:
		return
	var room := _pick_target()
	if room < 0:
		return
	var members: Array[CrewMember] = []
	for member in spare:
		if members.size() < int(enemy.boarding.get("party", 2)):
			members.append(member)
	warning = {"room": room, "time": WARNING_TIME, "members": members}
	_emit({"type": "boarding_warning", "room": room, "own_ship": true})


## Teilerfolg: Das Kommando an Bord hat genug sabotiert und beamt zurück auf sein Schiff.
func _recall_boarders() -> void:
	if player.intruders.is_empty() or not warning.is_empty() or captured or enemy.is_destroyed():
		return
	if player.intruder_sabotage - _wave_sabotage_start < RETURN_AFTER_SABOTAGE or not enemy_teleporter_ok():
		return
	var count := 0
	for member: CrewMember in player.intruders.duplicate():
		var room := player.layout.room_index_at(member.current_tile())
		player.release(member)
		if enemy.receive_crew(member):
			enemy.boarders.append(member)
			count += 1
		else:
			player.receive_boarder(member, maxi(room, 0))  # drüben kein Platz: bleibt hier
	if count > 0:
		enemy_charge = 0.0  # der Teleporter muss für ein weiteres Kommando erst wieder laden
		_emit({"type": "boarders_returned", "count": count, "own_ship": true})


## Zielraum für ein Enterkommando: zufällig unter Waffen, Schilden und Reaktor (heil bevorzugt),
## sonst irgendein Raum mit System.
func _pick_target() -> int:
	var rooms: Array[int] = []
	for id: String in TARGETS:
		var r := player.layout.room_of_system(id)
		if r >= 0 and player.get_system(id).usable() > 0:
			rooms.append(r)
	if rooms.is_empty():
		for r in player.layout.rooms.size():
			if player.systems.has(player.layout.rooms[r].system):
				rooms.append(r)
	if rooms.is_empty():
		return -1
	return rooms[_rng.randi() % rooms.size()]


func _check_capture(delta: float) -> void:
	if self_destruct >= 0.0:
		self_destruct -= delta
		if self_destruct <= 0.0:
			self_destruct = 0.0
			enemy.hull = 0
		return
	if captured or not enemy.had_crew or not enemy.crew.is_empty() or enemy.is_destroyed():
		return
	captured = true
	if enemy.boarding.get("self_destruct", false):
		self_destruct = SELF_DESTRUCT_TIME
		_emit({"type": "self_destruct", "time": SELF_DESTRUCT_TIME})


## Kampfende: Nach einer Kaperung kommen die eigenen Leute von drüben zurück; ist das Schiff zerstört
## oder weggesprungen (oder flieht man selbst), sind sie verloren. Gegner-Enterer an Bord ergeben
## sich (sie verschwinden). Liefert die Namen der Verlorenen.
func on_battle_end(outcome: String) -> Array[String]:
	var lost: Array[String] = []
	for member: CrewMember in player.away.duplicate():
		enemy.release(member)
		if outcome == "gekapert" and player.receive_crew(member):
			continue
		player.away.erase(member)
		player.death_causes[member.display_name] = "drueben"
		lost.append(member.display_name)
	if not player.intruders.is_empty():
		_emit({"type": "intruders_surrender", "count": player.intruders.size()})
		player.intruders.clear()
	warning = {}
	return lost


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func _emit(e: Dictionary) -> void:
	events.append(e)
