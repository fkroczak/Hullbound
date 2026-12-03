class_name RunState
extends RefCounted
## Ein Run: Modus, Sektor, Sternenkarte, Position, eigenes Schiff, Treibstoff und Rohstoffe,
## offene Dialoge (Ereignis, Händler, Reparaturstation). Reine Logik, keine Nodes.
##
## Modi:
## - "jagd" (Die Jagd): HUNT_SECTORS Sektoren mit je einem Boss am Ausgang. Die Jägerfront rückt
##   mit jedem Sprung um FRONT_STEP von links vor; nach HUNT_JUMPS Sprüngen hat sie den Ausgang
##   erreicht. Springen kann man trotzdem, solange Treibstoff da ist, aber jedes System hinter der
##   Front ist von den Jägern besetzt: Wer dort ankommt, muss gegen eine Jäger-Fregatte kämpfen
##   (`hunter_battle`), Händler und Ereignisse sind dort weg. Nach dem Sieg über den Boss geht es
##   in den nächsten Sektor (`sector_cleared`, dann `next_sector`), nach dem letzten ist der Run geschafft.
## - "endlos" (Endloses Universum): keine Front, kein Boss. Am Ausgang geht es sofort in den
##   nächsten Sektor; die Gegner werden mit jedem Sektor stärker. Punktzahl = erreichter Sektor.
##
## Das Schiff ist ein einziger ShipState, der von Kampf zu Kampf weitergereicht wird.
## Nichts wird automatisch repariert (siehe ShipState.end_combat): Hülle, Systemschäden, Lecks,
## Feuer und verletzte Crew bleiben. Während eines Sprungs vergehen JUMP_SHIP_TIME Sekunden an Bord:
## Brände breiten sich aus, Lecks saugen Luft ab. Systeme repariert die Crew im Kampf oder in der Zeit nach
## einem Sieg; die Hülle nur Händler, Reparaturstation oder Ereignisse. Die Reparaturstation
## setzt auch Systeme und Lecks instand.
##
## Ressourcen: Jeder Sprung kostet Treibstoff. Ohne Treibstoff bleibt nur das Notsignal: Es löst
## ein Ereignis aus dem Pool "notsignal" aus (Händler, Piraten, Gildenpatrouille).
## Rohstoffe gibt es als Beute nach Kämpfen und aus Ereignissen; sie bezahlen Händler und Reparaturen.
##
## Ansehen: Ereignisse setzen Merker (`flags`), z. B. "gilde_freund" (Händler billiger) oder
## "kolonie_dank" (eine Komplettreparatur in der Reparaturstation gratis).
##
## Aufträge: Ein Ereignis mit dem Effekt "quest" vergibt einen Auftrag. Sein Ziel ist ein anderes
## System im selben Sektor (2–4 Sprünge entfernt, möglichst unbesucht und vor der Jägerfront), die
## Karte markiert es. Dort wartet das Abschlussereignis (Pool "auftrag") mit mehreren Stufen, oft
## einem Kampf und großer Belohnung. Überrennt die Front das Ziel oder endet der Sektor, verfällt
## der Auftrag (`quest_note` meldet es). Hat das Abschlussereignis eine `frist` (Sprünge), muss das
## Ziel spätestens mit dem so vielten Sprung erreicht sein, sonst scheitert der Auftrag; die Effekte
## unter `fail` (falls vorhanden) treten dann ein.
##
## Rohstoffe aus Beute und Ereignissen werden mit `scrap_gain` aus data/run.json multipliziert.
##
## Startausrüstung (`loadout`, siehe Loadout und data/loadout.json): Schiffsvariante, Schwierigkeit,
## Crew, Waffen und Perks werden beim Start gewählt. Die Schwierigkeit verändert Gegnerhülle und
## Gegnerstufe, die Rohstoffe aus Beute und Ereignissen und den Start-Treibstoff; auf den höchsten
## Stufen auch das Reparaturtempo der Gegner, das Vorrücken der Jägerfront, die Preise bei Händler
## und Reparaturstation, die Schilde der Bosse und den Hüllenschaden gegen die Jäger.
##
## Dialoge: `dialog` ist leer oder {title, text, scene, choices: [{text, enabled, special}]}.
## Die Darstellung zeigt ihn an und ruft `choose(index)` auf. Solange ein Dialog offen ist,
## kann nicht gesprungen werden.

const ENEMIES_PATH := "res://data/enemies.json"
const RUN_PATH := "res://data/run.json"
const SHIPS_DIR := "res://data/ships/%s.json"
const MAX_CREW := 8
## Schiffszeit während eines Sprungs: Feuer breitet sich aus, Lecks lassen Luft entweichen,
## Crew arbeitet nur dort, wo sie gerade steht.
const JUMP_SHIP_TIME := 8.0
const MODE_HUNT := "jagd"
const MODE_ENDLESS := "endlos"
## Ereignis nach dem Sieg über den letzten Boss der Jagd (drei Enden, Effekt "ending"; das dritte braucht Beweise, requires.story).
const FINALE_EVENT := "finale"
## Jagd: so viele Sprünge, bis die Front den Ausgang erreicht, und so viele Sektoren bis zum Ziel.
const HUNT_JUMPS := 10
const HUNT_SECTORS := 4
## Lage der Jägerfront (x auf der Karte, 0..1) am Sektorstart und ihr Vorrücken je Sprung
## (Standard; die Schwierigkeit kann es ändern, siehe front_step()).
const FRONT_START := -0.12
const FRONT_STEP := 0.1
## Wellenform der Front (Ausschlag in x).
const FRONT_WAVE := 0.025

var seed_value := 0
var mode := MODE_HUNT
## Aktueller Sektor (Universum), ab 1.
var sector := 1
var map: StarMap
var ship: ShipState
var events: EventBook
## Aktueller Knoten (ID in map.nodes).
var current := 0
## Sprünge im aktuellen Sektor und im ganzen Run.
var jumps := 0
var total_jumps := 0
## Jägerfront (nur Jagd): x-Lage auf der Karte.
var front := FRONT_START
## Am aktuellen Knoten greifen die Jäger an (Knoten liegt hinter der Front).
var hunter_battle := false
## Boss besiegt, der Sprung in den nächsten Sektor steht an.
var sector_cleared := false
## Gerade aus einem Kampf geflohen: Der Sprung zum gewählten Ziel folgt sofort (jump_to).
var fleeing := false
## Besuchte Knoten -> true.
var visited: Dictionary = {}
## Knoten, deren Kampf vorbei ist (gewonnen oder entkommen) -> Ergebnis.
var cleared: Dictionary = {}
## Kämpfe, die ein Ereignis ausgelöst hat: Knoten -> Effekte nach dem Sieg.
var pending_battle: Dictionary = {}
## Fester Gegner für den aktuellen Knoten (Prolog: Jäger-Späher), Aufbau wie enemy_spec; leer =
## normal. Wird nicht gespeichert (der Prolog speichert nie).
var scripted_enemy: Dictionary = {}
## Ereignis je Ereignis-Knoten (beim Start festgelegt, damit die Karte Notrufe zeigen kann).
var node_events: Dictionary = {}
var fuel := 0
var scrap := 0
var flags: Dictionary = {}
## "" solange der Run läuft, sonst "geschafft" (letzter Boss besiegt) oder "verloren".
var result := ""
var dialog: Dictionary = {}
## Beute des letzten Kampfs als Text (für das Banner).
var last_reward := ""
## Händlerwaren im aktuellen Sektor: Knoten -> {weapons: [IDs], crew: [{name, species}]}.
## Beim ersten Besuch festgelegt, Gekauftes verschwindet.
var shop_stock: Dictionary = {}
## Der letzte Sprung war dank Treibstoffrecycler gratis (für den Hinweis).
var last_jump_free := false
## Offene Aufträge: Ziel-Knoten -> {event (Abschlussereignis), title, deadline (Sprung im Sektor, 0 = keine Frist)}.
var quests: Dictionary = {}
## Meldung für die Darstellung, wenn ein Auftrag verfallen ist ("" = keine); wer sie zeigt, leert sie.
var quest_note := ""
## Startausrüstung (vollständig, siehe Loadout.normalized); wird mitgespeichert.
var loadout: Dictionary = {}
## Gewähltes Ende nach dem Finale (Jagd): "konkordat", "zerstoert" oder "anklage", sonst "".
var ending := ""

var rules: Dictionary = {}
## Run-Protokoll für das Balancing (RunLog): Stationen mit Änderungen, Ergebnis, Ursache.
var run_log: RunLog
## Name des zuletzt erzeugten Gegners (für das Protokoll).
var _last_enemy := ""
var _enemy_table: Dictionary = {}
var _rng := RandomNumberGenerator.new()
## Was der offene Dialog ist: {kind: "event"|"result"|"shop"|"repair", ...}
var _ctx: Dictionary = {}
var _shop_note := ""
## Außenteam auf einer begehbaren Planetenkarte (Stufe einer Planeten-Ereigniskette), leer = keins.
## {title, seed, middle, goal, next, fail}. Solange es unterwegs ist, steht der Run wie bei einem
## offenen Dialog (kein Sprung, kein Kampf, kein Ausbau); ship_screen.gd zeigt die Karte.
var away: Dictionary = {}


func _init(p_seed := 0, p_mode := MODE_HUNT, p_loadout := {}) -> void:
	seed_value = p_seed if p_seed != 0 else randi()
	mode = p_mode if p_mode in [MODE_HUNT, MODE_ENDLESS] else MODE_HUNT
	_rng.seed = seed_value
	loadout = Loadout.normalized(p_loadout)
	ship = create_player_ship(loadout, seed_value)
	events = EventBook.load_default()
	_enemy_table = _load_json(ENEMIES_PATH)
	rules = _load_json(RUN_PATH)
	fuel = maxi(int(rules.get("start_fuel", 6)) + int(difficulty().get("start_fuel", 0)), 1)
	scrap = int(rules.get("start_scrap", 10)) + int(Loadout.ship(loadout.ship).get("start_scrap", 0))
	if not p_loadout.is_empty():
		scrap += Loadout.leftover_scrap(loadout)  # nicht ausgegebene Startpunkte
	_setup_sector()
	run_log = RunLog.for_run(self)


## Werte des gewählten Schwierigkeitsgrads (data/loadout.json: difficulties).
func difficulty() -> Dictionary:
	return Loadout.difficulty(str(loadout.get("difficulty", Loadout.DEFAULT_DIFFICULTY)))


## Faktor auf Rohstoffe aus Beute und Ereignissen (Run-Regel mal Schwierigkeit).
func scrap_gain() -> float:
	return float(rules.get("scrap_gain", 1.0)) * float(difficulty().get("scrap_gain", 1.0))


## Vorrücken der Jägerfront je Sprung.
func front_step() -> float:
	return float(difficulty().get("front_step", FRONT_STEP))


## Faktor auf Preise bei Händler und Reparaturstation.
func price_factor() -> float:
	return float(difficulty().get("price_factor", 1.0))


## Faktor auf den Hüllenschaden am eigenen Schiff im aktuellen Kampf (gegen die Jäger je nach Schwierigkeit).
func hull_damage_factor() -> float:
	return float(difficulty().get("hunter_damage", 1.0)) if hunter_battle else 1.0


## Faktor auf die Zeit, die Enterer je Sabotage-Stufe brauchen (Leicht: langsamer).
func sabotage_time_factor() -> float:
	return float(difficulty().get("sabotage_time", 1.0))


## Sprünge, bis die Front den Ausgang erreicht (bei schnellerer Front weniger als HUNT_JUMPS).
func hunt_jumps() -> int:
	return ceili(HUNT_JUMPS * FRONT_STEP / front_step() - 0.001)


## Neue Karte für den aktuellen Sektor; Schiff, Crew und Ressourcen bleiben.
func _setup_sector() -> void:
	map = StarMap.generate(hash([seed_value, sector]), "boss" if mode == MODE_HUNT else "ausgang")  # Endlos: keine Bosse
	current = map.start_id()
	visited = {current: true}
	cleared = {}
	pending_battle = {}
	node_events = {}
	shop_stock = {}
	jumps = 0
	front = FRONT_START
	hunter_battle = false
	sector_cleared = false
	fleeing = false
	if not quests.is_empty():
		quest_note = Loc.t("Neuer Sektor: offene Aufträge sind verfallen")
	quests = {}
	var used := {}
	for n in map.nodes:
		if n.type == "ereignis":
			var id := events.pick("ereignis", _rng, used)
			node_events[n.id] = id
			used[id] = true
	_place_planets()
	_place_encounters()
	_place_faltkern()


## Eigener Sprung vom geschafften Ausgang in den nächsten Sektor. Kostet wie jeder Sprung Treibstoff.
## `flight`: aus einem laufenden Kampf heraus (etwa Piraten nach einem Notsignal am Ausgang).
func can_leave_sector(flight := false) -> bool:
	return result == "" and sector_cleared and dialog.is_empty() and away.is_empty() and (flight or not needs_battle()) and fuel >= jump_cost()


func leave_sector() -> bool:
	if not can_leave_sector():
		return false
	run_log.begin(self, "sektor")
	_pay_jump()
	total_jumps += 1
	next_sector()
	_sector_encounter()
	return true


## Neuer Sektor (nach dem Boss bzw. am Ausgang im Endlos-Modus).
func next_sector() -> void:
	sector += 1
	ship.end_combat()
	ship.jump_charge = 0.0
	_setup_sector()


static func _load_json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if typeof(data) == TYPE_DICTIONARY else {}


## Eigenes Schiff nach der Startausrüstung (leer = Standardstart: Frachter, Mara Voss, Jonas Reil
## und Ilka Brandt, Pulslaser und Schwerlaser). Die Waffen bekommen der Reihe nach Energie, solange
## das Waffensystem reicht. `name_seed` bestimmt die Namen weiterer Crew.
static func create_player_ship(cfg := {}, name_seed := 1) -> ShipState:
	var c := Loadout.normalized(cfg)
	var stats := Loadout.ship_stats(c.ship)
	stats["weapons"] = c.weapons.duplicate()
	var capacity := int((stats.get("systems", {}) as Dictionary).get("waffen", 0))
	var powered := 0
	var used := 0
	for id: String in c.weapons:
		var need := Weapon.create(id).cost if Weapon.known(id) else 99
		if used + need > capacity:
			break
		used += need
		powered += 1
	stats["weapons_powered"] = powered
	stats["power"] = (stats.get("power", {}) as Dictionary).duplicate()
	var layout := ShipLayout.from_dict(stats)
	for error in layout.validate():
		push_error("%s: %s" % [c.ship, error])
	var s := ShipState.new(layout)
	var captain := s.add_crew("Mara Voss", "mensch", _start_tile(layout, "cockpit", Vector2i(9, 3)), {"cockpit": 3.0, "waffen": 1.0})
	captain.role = CrewMember.ROLE_CAPTAIN
	var starters := [
		["Jonas Reil", _start_tile(layout, "waffen", Vector2i(6, 6)), {"waffen": 3.0, "schilde": 1.0}],
		["Ilka Brandt", _start_tile(layout, "schilde", Vector2i(6, 0)), {"schilde": 2.0, "antrieb": 2.0}],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([name_seed, "crew"])
	var used_names := {"Mara Voss": true}
	for i in mini(c.crew.size(), Loadout.crew_max()):
		var species: String = c.crew[i] if Species.known(c.crew[i]) else Species.DEFAULT
		var member_name := ""
		if i < starters.size() and species == Species.DEFAULT:
			member_name = starters[i][0]
		else:
			var names: Array = (Species.value(species, "names", []) as Array).filter(func(n: String) -> bool: return not used_names.has(n))
			member_name = names[rng.randi_range(0, names.size() - 1)] if not names.is_empty() else Species.display_name(species)
		used_names[member_name] = true
		var xp: Dictionary = starters[i][2] if i < starters.size() else {}
		if i < starters.size() and layout.is_walkable(starters[i][1]) and s.crew_at_tile(starters[i][1]) == null:
			s.add_crew(member_name, species, starters[i][1], xp)
		else:
			var m := s.add_crew_anywhere(member_name, species)
			if m:
				m.experience = xp.duplicate()
	for id: String in c.perks:
		grant_perk(s, id)
	s.in_combat = false
	return s


## Startplatz im Raum eines Systems: die gewohnte Kachel des Frachters, sonst die Konsole bzw. die
## erste Kachel des Raums (andere Schiffe haben andere Grundrisse).
static func _start_tile(layout: ShipLayout, system: String, frachter_tile: Vector2i) -> Vector2i:
	var room := layout.room_of_system(system)
	if room < 0:
		return frachter_tile
	if layout.room_index_at(frachter_tile) == room:
		return frachter_tile
	var console: Variant = layout.console_of(room)
	return console if console != null else layout.rooms[room].pos


## Perk einbauen (Kauf oder Startausrüstung); Panzerung erhöht Hülle und Maximum sofort.
static func grant_perk(s: ShipState, id: String) -> bool:
	if Upgrades.perk(id).is_empty() or s.has_perk(id):
		return false
	s.perks.append(id)
	var hull := int(Upgrades.perk(id).get("hull", 0))
	if hull != 0:
		s.max_hull += hull
		s.hull += hull
	return true


func node() -> Dictionary:
	return map.node(current)


## Sprünge im aktuellen Sektor.
func jumps_done() -> int:
	return jumps


func jump_cost() -> int:
	return int(rules.get("jump_cost", 1))


func is_hunt() -> bool:
	return mode == MODE_HUNT


## Lage der Front auf Höhe y (leicht gewellt).
func front_at(y: float, at_front := front) -> float:
	return at_front + FRONT_WAVE * sin(y * TAU * 1.5 + sector * 1.7)


## Liegt der Knoten hinter der Jägerfront? (Nur Jagd.)
func is_overrun(id: int, at_front := front) -> bool:
	if mode != MODE_HUNT:
		return false
	var p: Vector2 = map.node(id).pos
	return p.x <= front_at(p.y, at_front)


## Wie viele Sprünge noch, bis die Front den Knoten erreicht (0 = schon überrannt, -1 = nie).
func jumps_until_overrun(id: int) -> int:
	if mode != MODE_HUNT:
		return -1
	for k in 30:
		if is_overrun(id, front + k * front_step()):
			return k
	return -1


## Ein Notruf-Ereignis wartet an diesem Knoten (auf der Karte sichtbar).
func is_beacon(id: int) -> bool:
	return node_events.has(id) and events.get_event(node_events[id]).get("beacon", false)


## Sensorstufe für Karte und Planeten-Scan (Energie in den Sensoren).
func sensor_level() -> int:
	return ship.level("sensoren")


## Notruf an diesem Knoten, nah genug für die Sensoren (Sensors.distress_range).
func beacon_in_range(id: int) -> bool:
	if not is_beacon(id) or visited.has(id) or is_overrun(id):
		return false
	var d := map.distance(current, id)
	return d >= 0 and d <= Sensors.distress_range(sensor_level())


## Was die Sensoren über ein unbekanntes System sagen: "kampf", "ereignis", "leer" oder "" (nichts
## bekannt: besucht, zu weit weg, Sonderknoten). Siehe Sensors.scan_range.
func scanned_type(id: int) -> String:
	var n := map.node(id)
	if visited.has(id) or is_overrun(id) or not (n.type in ["kampf", "ereignis", "leer"]):
		return ""
	var d := map.distance(current, id)
	if d < 0 or d > Sensors.scan_range(sensor_level()):
		return ""
	return str(n.type)


## Planeten-Scan für das Infofeld: Zeilen je nach Sensorstufe (Sensors.planet_lines), ohne Energie
## ein Hinweis darauf.
func planet_scan(id: int) -> Array[String]:
	var out: Array[String] = []
	if map.node(id).type != "planet" or not node_events.has(id):
		return out
	var level := sensor_level()
	if level <= 0:
		out.append(Loc.t("Scan: Sensoren ohne Energie"))
		return out
	var scan: Dictionary = events.get_event(node_events[id]).get("scan", {})
	for line: Array in Sensors.planet_lines(scan, level):
		out.append(Loc.t(str(line[1])))
	if level < Sensors.POWER:
		out.append(Loc.t("Mehr Energie in den Sensoren: genauerer Scan"))
	return out


func can_jump_to(id: int, flight := false) -> bool:
	return result == "" and not sector_cleared and dialog.is_empty() and away.is_empty() and (flight or not needs_battle()) \
		and fuel >= jump_cost() and node().links.has(id)


## Springt zum Knoten (auch zurück zu besuchten). Die Front rückt vor. Am Ziel öffnet sich je nach
## Typ ein Dialog (Ereignis beim ersten Besuch, Händler, Reparaturstation), hinter der Front greifen
## die Jäger an. Am Ausgang im Endlos-Modus ist der Sektor geschafft (`sector_cleared`); in den
## nächsten Sektor geht es erst mit einem eigenen Sprung (`next_sector`).
func jump_to(id: int) -> bool:
	if not can_jump_to(id):
		return false
	run_log.begin(self, "sprung", id)
	_pay_jump()
	fleeing = false
	ship.end_combat()
	_pass_ship_time(JUMP_SHIP_TIME)
	ship.jump_charge = 0.0  # am Ziel lädt der Antrieb neu
	current = id
	jumps += 1
	total_jumps += 1
	_expire_quests(id)
	if mode == MODE_HUNT:
		front += front_step()
		_drop_overrun_quests()
	var first_visit := not visited.has(id)
	visited[id] = true
	if result != "":
		return true
	if is_overrun(id):
		hunter_battle = true
		return true
	if mode == MODE_ENDLESS and node().type == "ausgang":
		sector_cleared = true
		return true
	if quests.has(id):
		var quest: Dictionary = quests[id]
		quests.erase(id)
		run_log.note("quest", str(quest.event))
		_open_event(quest.event)
		return true
	if first_visit or node().type in ["haendler", "reparatur"]:
		_open_node_dialog()
	return true


## Ziele hinter der Front sind von den Jägern besetzt: Der Auftrag verfällt.
func _drop_overrun_quests() -> void:
	for id: int in quests.keys():
		if is_overrun(id):
			quest_note = Loc.t("Auftrag verloren: Die Jäger haben das Ziel besetzt (%s)") % Loc.t(quests[id].title)
			quests.erase(id)


## Frist abgelaufen: Wer mit diesem Sprung nicht am Ziel ist, kommt zu spät.
func _expire_quests(arrived: int) -> void:
	for id: int in quests.keys():
		var q: Dictionary = quests[id]
		if id != arrived and int(q.get("deadline", 0)) > 0 and jumps >= int(q.deadline):
			quests.erase(id)
			var parts := _apply(events.get_event(q.event).get("fail", {}))
			quest_note = Loc.t("Auftrag gescheitert, Frist abgelaufen: %s") % Loc.t(q.title)
			if not parts.is_empty():
				quest_note += " · " + " · ".join(parts)


## Sprünge, die für den Auftrag am Knoten noch bleiben (-1 = keine Frist).
func quest_jumps_left(id: int) -> int:
	var deadline := int(quests.get(id, {}).get("deadline", 0))
	return deadline - jumps if deadline > 0 else -1


## Auftrag annehmen: Ziel wählen und auf der Karte markieren. Liefert den Text für den Dialog.
func _start_quest(event_id: String) -> String:
	var e := events.get_event(event_id)
	var limit := int(e.get("frist", 0))
	var target := _quest_target(limit)
	if e.is_empty() or target < 0:
		return Loc.t("Kein Ziel in Reichweite: Der Auftrag entfällt")
	quests[target] = {"event": event_id, "title": str(e.get("quest", e.get("title", ""))),
		"deadline": jumps + limit if limit > 0 else 0}
	if limit > 0:
		return Loc.t("Auftrag: %s · Ziel markiert, Frist %d Sprünge") % [Loc.t(quests[target].title), limit]
	return Loc.t("Auftrag: %s · Ziel auf der Karte markiert") % Loc.t(quests[target].title)


## Ziel eines neuen Auftrags: Ereignis- oder leeres System, möglichst 2–4 Sprünge entfernt und
## unbesucht; nie eines, das die Jäger erreichen, bevor man dort sein kann, und mit Frist nur eines,
## das in der Frist erreichbar ist. -1 = keines.
func _quest_target(limit := 0) -> int:
	var best: Array[int] = []
	var other: Array[int] = []
	for n: Dictionary in map.nodes:
		var id: int = n.id
		if id == current or quests.has(id) or not n.type in ["ereignis", "leer"] or is_overrun(id):
			continue
		var d := map.distance(current, id)
		if d < 1 or (limit > 0 and d > limit):
			continue
		var soon := jumps_until_overrun(id)
		if soon >= 0 and soon <= d + 1:
			continue
		if d >= 2 and d <= (mini(4, limit) if limit > 0 else 4) and not visited.has(id):
			best.append(id)
		else:
			other.append(id)
	var pool := best if not best.is_empty() else other
	return pool[_rng.randi() % pool.size()] if not pool.is_empty() else -1


## Ist an diesem Knoten ein Auftrag zu erledigen?
func is_quest_target(id: int) -> bool:
	return quests.has(id)


## Treibstoff für einen Sprung; der Treibstoffrecycler spart ihn manchmal.
func _pay_jump() -> void:
	var chance := ship.perk_value("free_jump")
	last_jump_free = chance > 0.0 and _rng.randf() < chance
	if not last_jump_free:
		fuel -= jump_cost()


## Lässt an Bord Zeit vergehen (ohne Kampf). Wer dabei stirbt, ist tot; ohne Crew ist der Run verloren.
func _pass_ship_time(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		ship.update(0.1)
		t += 0.1
	ship.events.clear()
	if ship.is_crew_dead():
		result = "verloren"


func _open_node_dialog() -> void:
	match node().type:
		"ereignis":
			_open_event(node_events.get(current, ""))
		"haendler":
			_shop_note = ""
			_open_shop("main")
		"reparatur":
			_shop_note = ""
			_open_repair()
		"planet":
			_open_event(node_events.get(current, ""))
		"leer", "kampf":
			# Begegnung (fremdes Schiff) bzw. Funkspruch vor dem Kampf, siehe _place_encounters
			if node_events.has(current) and not cleared.has(current):
				_open_event(node_events[current])


## Ohne Treibstoff festsitzen: Notsignal senden (auch am geschafften Ausgang).
func can_send_distress() -> bool:
	return result == "" and dialog.is_empty() and away.is_empty() and not needs_battle() and fuel < jump_cost() \
		and (node().type != "boss" or cleared.has(current))


## In der Jagd kostet das Warten auf Antwort Zeit: Die Front rückt einen Schritt vor. Steht das Schiff
## danach hinter der Front, antworten die Jäger (Kampf statt Ereignis).
func send_distress() -> bool:
	if not can_send_distress():
		return false
	run_log.note("distress", true)
	if mode == MODE_HUNT:
		front += front_step()
		_drop_overrun_quests()
		if is_overrun(current):
			hunter_battle = true
			return true
	_open_event(events.pick("notsignal", _rng))
	return true


## Am aktuellen Knoten wartet ein Gegner, der noch nicht besiegt oder abgehängt ist.
## Wer vor dem Boss flieht, springt weg; der Boss wartet weiter am Ausgang.
func needs_battle() -> bool:
	if result != "" or fleeing or not dialog.is_empty() or not away.is_empty():
		return false
	if hunter_battle or pending_battle.has(current):
		return true  # auch am geschafften Ausgang, etwa nach einem Notsignal
	if sector_cleared:
		return false
	var type: String = node().type
	return (type == "kampf" or type == "boss") and not cleared.has(current)


## Chance, dass der wartende Gegner einmal flieht, sobald seine Hülle auf enemy_flee_hull() fällt.
## Jäger (auch der Prolog-Späher) und Bosse fliehen nie; in Sektor 1 seltener (data/enemies.json,
## flee.chance_by_sector, der letzte Wert gilt danach und ist die Obergrenze), mal flee_factor
## der Schwierigkeit, höchstens bis zu dieser Obergrenze.
func enemy_flee_chance() -> float:
	if hunter_battle or is_boss_battle() or bool(enemy_spec().get("hunter", false)):
		return 0.0
	var by_sector: Array = (_enemy_table.get("flee", {}) as Dictionary).get("chance_by_sector", [0.35])
	if by_sector.is_empty():
		return 0.0
	var cap := float(by_sector[-1])
	var base := float(by_sector[clampi(sector - 1, 0, by_sector.size() - 1)])
	return clampf(base * float(difficulty().get("flee_factor", 1.0)), 0.0, cap)


func enemy_flee_hull() -> float:
	return float((_enemy_table.get("flee", {}) as Dictionary).get("hull", 0.25))


## Der wartende Gegner ist der Boss (nicht die Jäger und kein Ereigniskampf davor).
func is_boss_battle() -> bool:
	return needs_battle() and not hunter_battle and not pending_battle.has(current) and node().type == "boss"


## Ergebnis eines Kampfs am aktuellen Knoten: "sieg", "entkommen", "gegner_entkommen" oder "niederlage".
## Nach einer Flucht folgt der Sprung (jump_to) zum gewählten Ziel.
## "gekapert" (ganze Gegner-Crew tot) zählt wie ein Sieg, bringt aber mehr Beute (siehe capture in
## data/run.json): Rohstoffe × scrap_factor, Treibstoff aus den Tanks und mit weapon_chance eine der
## Waffen des Gegners (`enemy_weapons`, IDs).
func finish_battle(outcome: String, enemy_weapons: Array = []) -> void:
	last_reward = ""
	var kind := "jaeger" if hunter_battle else ("boss" if is_boss_battle() else ("ereignis" if pending_battle.has(current) else "kampf"))
	run_log.note("battles", {"enemy": _last_enemy, "kind": kind, "outcome": outcome})
	var captured := outcome == "gekapert"
	if captured:
		outcome = "sieg"
	match outcome:
		"niederlage":
			result = "verloren"
		"sieg":
			var parts: Array[String] = []
			if hunter_battle:
				hunter_battle = false
				parts = _apply(_roll_loot(_enemy_table.get("hunter", {}).get("reward", {})))
				if node().type != "boss":
					cleared[current] = outcome  # die Jäger haben das System besetzt, der alte Gegner ist weg
			elif is_boss_battle():
				parts = _apply(boss_loot())
				cleared[current] = outcome
				if is_hunt() and sector >= HUNT_SECTORS:
					_open_event(FINALE_EVENT)  # Haven Prime: Entscheidung über den Kristall beendet den Run
					if dialog.is_empty():
						result = "geschafft"
				else:
					sector_cleared = true
			else:
				var elite := is_elite(current) and not pending_battle.has(current)
				var elite_def: Dictionary = _enemy_table.get("elite", {}) if elite else {}
				var loot := _roll_loot(_stage_for(_depth(node().column) + int(elite_def.get("depth_bonus", 0))).get("reward", {}))
				loot["scrap"] = int(loot.get("scrap", 0)) + (sector - 1) * int(_enemy_table.get("scrap_per_sector", 0))
				if elite:
					loot["scrap"] = roundi(int(loot.scrap) * float(elite_def.get("loot_factor", 1.0)))
					loot["fuel"] = int(loot.get("fuel", 0)) + int(elite_def.get("fuel_bonus", 0))
				if captured:
					var cap: Dictionary = rules.get("capture", {})
					loot["scrap"] = roundi(int(loot.scrap) * float(cap.get("scrap_factor", 1.5)))
					loot["fuel"] = int(loot.get("fuel", 0)) + int(cap.get("fuel", 2))
					if not enemy_weapons.is_empty() and _rng.randf() < float(cap.get("weapon_chance", 0.5)):
						loot["weapon"] = str(enemy_weapons[_rng.randi() % enemy_weapons.size()])
				parts = _apply(loot)
				if pending_battle.has(current):
					parts.append_array(_apply(pending_battle[current]))
					parts.append_array(_quest_module_bonus())
				pending_battle.erase(current)
				cleared[current] = outcome
			last_reward = " · ".join(parts)
			ship.end_combat()
		"gegner_entkommen":
			# Der Gegner ist weggesprungen: keine Beute, das System ist danach ruhig.
			pending_battle.erase(current)
			hunter_battle = false
			cleared[current] = outcome
			ship.end_combat()
		"entkommen":
			pending_battle.erase(current)
			hunter_battle = false
			fleeing = true
			if node().type != "boss":
				cleared[current] = outcome
			ship.end_combat()


## Seltene Beute aus Ereignis- und Auftragskämpfen: der Teleporter (ab seinem Sektor, nur wenn er
## eingebaut werden kann).
func _quest_module_bonus() -> Array[String]:
	var m := Upgrades.module("teleporter")
	if sector < int(m.get("from_sector", 2)) or module_problem("teleporter") != "" \
			or _rng.randf() >= float(m.get("quest_chance", 0.0)):
		return []
	return _apply({"module": "teleporter"})


## Beute nach einem Sieg; der Bergungsgreifer bringt mehr Rohstoffe.
## Beute für den Boss dieses Sektors: eigenes `reward` (sonst das gemeinsame) plus feste Beute
## (`bonus`: Waffe, Perk, Modul, volle Hülle), siehe data/enemies.json.
func boss_loot() -> Dictionary:
	var def := boss_def()
	var loot := _roll_loot(def.get("reward", _enemy_table.get("boss", {}).get("reward", {})))
	var bonus: Dictionary = def.get("bonus", {})
	for key: String in bonus:
		loot[key] = bonus[key]
	return loot


func _roll_loot(reward: Dictionary) -> Dictionary:
	var loot := {}
	for key: String in reward:
		var span: Array = reward[key]
		loot[key] = _rng.randi_range(int(span[0]), int(span[1]))
	if loot.has("scrap"):
		loot["scrap"] = roundi(int(loot.scrap) * (1.0 + ship.perk_value("loot_bonus")))
	return loot


## Punktzahl für die Bestenliste: erreichter Sektor (Endlos) bzw. geschaffte Sektoren (Jagd).
func score() -> int:
	return sector


# --- Dialoge ---


## Wählt eine Option im offenen Dialog. Falsch, wenn sie nicht verfügbar ist.
func choose(index: int) -> bool:
	if dialog.is_empty() or index < 0 or index >= dialog.choices.size() or not dialog.choices[index].enabled:
		return false
	match _ctx.kind:
		"event":
			_choose_event(index)
		"result":
			_close_result()
		"shop":
			_choose_shop(index)
		"repair":
			_choose_repair(index)
	return true


## Führt die Wahl (in irgendeinem Ausgang) zur Landung? Dann rückt in der Jagd die Front vor.
static func _choice_lands(choice: Dictionary) -> bool:
	for o: Dictionary in choice.get("outcomes", []):
		if bool((o.get("effects", {}) as Dictionary).get("land", false)):
			return true
	return false


func _open_event(id: String) -> void:
	var e := events.get_event(id)
	if e.is_empty():
		dialog = {}
		return
	run_log.note("events", id)
	var choices: Array[Dictionary] = []
	var options: Array[Dictionary] = []
	for c: Dictionary in e.choices:
		var req: Dictionary = c.get("requires", {})
		if req.has("flag") and not flags.has(req.flag):
			continue  # Ansehens-Optionen erscheinen nur, wenn man sie hat
		if req.has("species") and not has_species(req.species):
			continue  # Spezies-Optionen nur mit passender Crew an Bord
		var cost: Dictionary = c.get("cost", {})
		var label: String = Loc.t(c.text)
		if not cost.is_empty():
			label += " (%s)" % _cost_text(cost)
		if mode == MODE_HUNT and _choice_lands(c):
			# Landen lässt die Front vorrücken: vorher sagen, nicht erst danach
			label += " (%s)" % (Loc.t("Jäger holen dich hier ein!") if is_overrun(current, front + front_step())
				else Loc.t("Jäger rücken 1 Sprung vor"))
		var enabled := _can_pay(cost) and ship.crew.size() >= int(req.get("crew_min", 0))
		if req.has("story"):
			# Beweise aus dem Lexikon (über alle Runs): fehlt etwas, bleibt die Option ausgegraut mit Zähler
			var needed: Array = req.story
			var known := needed.filter(func(sid: Variant) -> bool: return Codex.is_known(Codex.KIND_STORY, str(sid))).size()
			if known < needed.size():
				label += " (%s)" % (Loc.t("Beweise: %d von %d") % [known, needed.size()])
				enabled = false
		choices.append({"text": label, "enabled": enabled, "special": req.has("flag") or req.has("species") or req.has("story")})
		options.append(c)
	dialog = {"title": Loc.t(e.title), "text": Loc.t(e.text), "scene": e.get("scene", ""), "choices": choices,
		"ship": _event_ship(e), "ship_tint": e.get("ship_tint", ""), "talk": _talk(e.get("talk", []))}
	_ctx = {"kind": "event", "id": id, "options": options}


## Schiff im Ereignisbild: `ship` aus dem Ereignis; ENEMY_SHIP zeigt den Gegner, der an diesem
## Knoten wartet (Funkspruch vor dem Kampf).
const ENEMY_SHIP := "@gegner"
func _event_ship(e: Dictionary) -> String:
	var ship_id := str(e.get("ship", ""))
	if ship_id == ENEMY_SHIP:
		return str(enemy_spec().get("ship", "")).get_file().get_basename()
	return ship_id


## Sprecher für die eigenen Zeilen im Gespräch (`talk`): der Captain.
const TALK_SELF := "@du"
## Gespräch als Interview: [[Sprecher, Zeile], …] -> [{who, line, own}], übersetzt. TALK_SELF
## steht für den eigenen Captain (Ich-Perspektive), sonst der Name der Gegenseite.
func _talk(lines: Array) -> Array:
	var out: Array = []
	for entry: Array in lines:
		var own := str(entry[0]) == TALK_SELF
		var who := Loc.t(str(entry[0]))
		if own:
			who = Loc.t("Du")
			for m in ship.crew:
				if m.is_captain():
					who = m.display_name.get_slice(" ", 0)
					break
		out.append({"who": who, "line": Loc.t(str(entry[1])), "own": own})
	return out


## Ist jemand dieser Spezies an Bord?
func has_species(species: String) -> bool:
	return ship.crew.any(func(m: CrewMember) -> bool: return m.species == species)


func _choose_event(index: int) -> void:
	var choice: Dictionary = _ctx.options[index]
	_pay(choice.get("cost", {}))
	var outcomes: Array = choice.outcomes
	var total := 0.0
	for o: Dictionary in outcomes:
		total += float(o.get("weight", 1.0))
	var roll := _rng.randf() * total
	var outcome: Dictionary = outcomes.back()
	for o: Dictionary in outcomes:
		roll -= float(o.get("weight", 1.0))
		if roll <= 0.0:
			outcome = o
			break
	var parts := _apply(outcome.get("effects", {}))
	var text: String = Loc.t(outcome.text)
	if not parts.is_empty():
		text += "\n\n" + " · ".join(parts)
	var fights: bool = bool(outcome.get("battle", false)) or (outcome.get("next", "") == "" and node().type == "kampf"
		and not cleared.has(current) and not sector_cleared)  # Verhandlung gescheitert: der Gegner am Knoten greift an
	var follow := Loc.t("Kampf!") if fights else Loc.t("Weiter")
	if result == "verloren":
		follow = Loc.t("Run vorbei")
	elif result == "geschafft":
		follow = Loc.t("Ende")
	dialog = {"title": dialog.title, "text": text, "scene": dialog.scene,
		"choices": [{"text": follow, "enabled": true, "special": false}],
		"ship": dialog.get("ship", ""), "ship_tint": dialog.get("ship_tint", ""), "talk": _talk(outcome.get("talk", []))}
	_ctx = {"kind": "result", "battle": outcome.get("battle", false), "victory": outcome.get("victory", {}),
		"next": outcome.get("next", ""), "walk": outcome.get("walk", {}), "title": dialog.title}
	if not (_ctx.walk as Dictionary).is_empty():
		dialog.choices[0].text = Loc.t("Außenteam wählen")


func _close_result() -> void:
	var ctx := _ctx
	dialog = {}
	_ctx = {}
	if result != "":
		return
	if not (ctx.get("walk", {}) as Dictionary).is_empty():
		_start_away(ctx.walk, ctx.get("title", ""))
	elif ctx.next != "":
		_open_event(ctx.next)
	elif ctx.battle:
		pending_battle[current] = ctx.victory
	elif node().type == "planet" and is_overrun(current):
		hunter_battle = true  # die Landung hat zu lange gedauert: Die Jäger sind da


# --- Händler und Reparaturstation ---


## Rabatt beim Händler: Gildenbrief billiger, schlechter Ruf (`ruf_schlecht`) teurer (negativ).
func _discount() -> float:
	var d := float(rules.get("guild_discount", 0.0)) if flags.has("gilde_freund") else 0.0
	if flags.has("ruf_schlecht"):
		d -= float(rules.get("bad_reputation_markup", 0.0))
	return d


func _price(base: int) -> int:
	return maxi(1, roundi(base * (1.0 - _discount()) * price_factor()))


## Preis an der Reparaturstation (nur Schwierigkeit, kein Gildenrabatt).
func _repair_price(base: int) -> int:
	return maxi(1, roundi(base * price_factor()))


func _shop_offers() -> Array[Dictionary]:
	var s: Dictionary = rules.get("shop", {})
	var amount := int(s.get("hull_amount", 5))
	var missing := ship.max_hull - ship.hull
	if missing <= 0:
		missing = 99  # volle Hülle: zeigt die normale Menge (Kauf ist dann gesperrt)
	return _warn_last_fuel([
		{"text": Loc.t("1 Treibstoff kaufen"), "cost": {"scrap": _price(int(s.get("fuel_price", 3)))}, "fuel": 1},
		{"text": Loc.t("Hülle +%d reparieren") % mini(amount, missing), "cost": {"scrap": _price(int(s.get("hull_price", 8)))},
			"hull": amount, "needs_damage": true},
		{"text": Loc.t("Hülle +%d gegen Treibstoff") % mini(int(s.get("hull_for_fuel", 3)), missing), "cost": {"fuel": 1},
			"hull": int(s.get("hull_for_fuel", 3)), "needs_damage": true},
	])


## Kostet ein Angebot so viel Treibstoff, dass danach keiner mehr für einen Sprung bleibt, steht das
## im Text (Tausch bleibt erlaubt; ohne Treibstoff hilft nur das Notsignal).
func _warn_last_fuel(offers: Array[Dictionary]) -> Array[Dictionary]:
	for o in offers:
		var cost := int(o.get("cost", {}).get("fuel", 0))
		if cost > 0 and fuel >= cost and fuel - cost < jump_cost():
			o.text = str(o.text) + " · " + Loc.t("letzter Treibstoff!")
			o["last_fuel"] = true
	return offers


## Händler: Hauptseite (Vorräte, Hülle), Seite „Waffen“ (kaufen, verkaufen) und Seite „Crew“ (anheuern).
func _open_shop(page := "main") -> void:
	var stock := _stock()
	var text := ""
	var choices: Array[Dictionary] = []
	match page:
		"weapons":
			text = Loc.t("Waffen der Gilde. Neue Waffen kommen in einen freien Waffenplatz, sonst ins Lager (%d/%d). Verkauft wird zum halben Preis.") \
				% [ship.stored_weapons.size(), Upgrades.weapon_storage()]
			var room := ship.weapons.size() < ship.weapon_slots() or ship.stored_weapons.size() < Upgrades.weapon_storage()
			for id: String in stock.weapons:
				var cost := {"scrap": _price(Weapon.price_of(id))}
				choices.append({"text": Loc.t("%s kaufen · %s (%s)") % [Weapon.name_of(id), Weapon.summary(id), _cost_text(cost)],
					"enabled": _can_pay(cost) and room, "special": false})
			var owned := ship.all_weapon_ids()
			for i in owned.size():
				var stored := i >= ship.weapons.size()
				var label := Loc.t("%s verkaufen (+%d Rohstoffe)") % [Weapon.name_of(owned[i]), sell_price(owned[i])]
				if stored:
					label += " · " + Loc.t("Lager")
				choices.append({"text": label, "enabled": owned.size() > 1, "special": false})
			if stock.weapons.is_empty():
				text += " " + Loc.t("Ausverkauft.")
		"crew":
			text = Loc.t("Im Hafen warten Leute auf eine Heuer. Platz an Bord: %d/%d.") % [ship.crew.size(), MAX_CREW]
			for c: Dictionary in stock.crew:
				var cost := {"scrap": _price(Upgrades.crew_price(c.species))}
				var traits := ", ".join(PackedStringArray(Species.traits(c.species)))
				choices.append({"text": Loc.t("%s (%s) anheuern (%s)") % [c.name, Species.display_name(c.species), _cost_text(cost)],
					"enabled": _can_pay(cost) and ship.crew.size() < MAX_CREW, "special": false})
				text += "\n%s: %s" % [Species.display_name(c.species), traits]
			if stock.crew.is_empty():
				text += " " + Loc.t("Niemand mehr da.")
		_:
			page = "main"
			text = Loc.t("Ein Handelsposten der Gilde. Bezahlt wird in Rohstoffen oder Treibstoff.")
			for offer in _shop_offers():
				var enabled: bool = _can_pay(offer.cost) and not (offer.get("needs_damage", false) and ship.hull >= ship.max_hull)
				choices.append({"text": "%s (%s)" % [offer.text, _cost_text(offer.cost)], "enabled": enabled, "special": false})
			choices.append({"text": Loc.t("Waffen kaufen und verkaufen …"), "enabled": true, "special": false})
			choices.append({"text": Loc.t("Crew anheuern …"), "enabled": true, "special": false})
	if flags.has("gilde_freund"):
		text += Loc.t(" Euer Gildenbrief bringt %d %% Rabatt.") % roundi(float(rules.get("guild_discount", 0.0)) * 100.0)
	if flags.has("ruf_schlecht"):
		text += Loc.t(" Euer Ruf ist euch vorausgeeilt: %d %% Aufschlag.") % roundi(float(rules.get("bad_reputation_markup", 0.0)) * 100.0)
	if _shop_note != "":
		text += "\n\n" + _shop_note
	choices.append({"text": Loc.t("Ablegen") if page == "main" else Loc.t("Zurück"), "enabled": true, "special": false})
	dialog = {"title": Loc.t("Händler"), "text": text, "scene": "station", "choices": choices}
	_ctx = {"kind": "shop", "page": page}


func _choose_shop(index: int) -> void:
	var page: String = _ctx.get("page", "main")
	var stock := _stock()
	match page:
		"weapons":
			if index < stock.weapons.size():
				var id: String = stock.weapons[index]
				_pay({"scrap": _price(Weapon.price_of(id))})
				ship.add_weapon(id)
				stock.weapons.remove_at(index)
				_shop_note = Loc.t("Gekauft: ") + Weapon.name_of(id)
				_open_shop(page)
				return
			index -= stock.weapons.size()
			var owned := ship.all_weapon_ids()
			if index < owned.size():
				var price := sell_price(owned[index])
				var sold := ship.remove_weapon_at(index)
				scrap += price
				_shop_note = Loc.t("Verkauft: %s (+%d Rohstoffe)") % [Weapon.name_of(sold), price]
				_open_shop(page)
				return
		"crew":
			if index < stock.crew.size():
				var c: Dictionary = stock.crew[index]
				_pay({"scrap": _price(Upgrades.crew_price(c.species))})
				if ship.add_crew_anywhere(c.name, c.species):
					stock.crew.remove_at(index)
					_shop_note = Loc.t("%s (%s) kommt an Bord") % [c.name, Species.display_name(c.species)]
				_open_shop(page)
				return
		_:
			var offers := _shop_offers()
			if index < offers.size():
				var offer: Dictionary = offers[index]
				_pay(offer.cost)
				var effects := {}
				for key in ["fuel", "hull"]:
					if offer.has(key):
						effects[key] = offer[key]
				_shop_note = Loc.t("Gekauft: ") + " · ".join(_apply(effects))
				_open_shop()
				return
			index -= offers.size()
			if index < 2:
				_shop_note = ""
				_open_shop(["weapons", "crew"][index])
				return
			dialog = {}
			_ctx = {}
			return
	_shop_note = ""
	_open_shop()  # Zurück zur Hauptseite


## Verkaufspreis einer Waffe (ohne Gildenrabatt).
func sell_price(weapon_id: String) -> int:
	return maxi(1, roundi(Weapon.price_of(weapon_id) * Upgrades.sell_factor()))


## Waren des Händlers am aktuellen Knoten, beim ersten Besuch aus dem Seed festgelegt.
func _stock() -> Dictionary:
	if shop_stock.has(current):
		return shop_stock[current]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, current, "haendler"])
	var pool := Weapon.all_ids()
	var weapons: Array = []
	for i in mini(Upgrades.shop_weapons(), pool.size()):
		weapons.append(pool.pop_at(rng.randi() % pool.size()))
	var crew: Array = []
	var taken: Array = ship.crew.map(func(m: CrewMember) -> String: return m.display_name)
	for i in Upgrades.crew_offers():
		var species := Species.pick(rng)
		var names: Array = (Species.value(species, "names", []) as Array).filter(func(n: String) -> bool: return not taken.has(n))
		if names.is_empty():
			continue
		var name: String = names[rng.randi() % names.size()]
		taken.append(name)
		crew.append({"name": name, "species": species})
	shop_stock[current] = {"weapons": weapons, "crew": crew}
	_stock_extras(shop_stock[current])
	return shop_stock[current]


## Perks und Batterie im Angebot (auch für Händlerwaren aus älteren Spielständen nachgetragen).
func _stock_extras(stock: Dictionary) -> void:
	if stock.has("perks"):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, current, "haendler_perks"])
	var pool := Upgrades.perk_ids().filter(func(id: String) -> bool: return not ship.has_perk(id))
	var perks: Array = []
	for i in mini(Upgrades.shop_perks(), pool.size()):
		perks.append(pool.pop_at(rng.randi() % pool.size()))
	stock["perks"] = perks
	stock["battery"] = rng.randf() < float(Upgrades.defs().get("battery_chance", 0.0))
	_stock_modules(stock)


## Module im Angebot (ab ihrem Sektor, mit ihrer Chance; auch für ältere Spielstände nachgetragen).
func _stock_modules(stock: Dictionary) -> void:
	if stock.has("modules"):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, current, "haendler_module"])
	var mods: Array = []
	for id in Upgrades.module_ids():
		var m := Upgrades.module(id)
		if rng.randf() < float(m.get("chance", 0.0)) and sector >= int(m.get("from_sector", 1)):
			mods.append(id)
	stock["modules"] = mods


func module_price(id: String) -> int:
	return _price(int(Upgrades.module(id).get("price", 50)))


## Warum das Modul nicht eingebaut werden kann ("" = es geht, abgesehen vom Preis).
func module_problem(id: String) -> String:
	if ship.systems.has(id):
		return Loc.t("schon an Bord")
	if not _has_free_expansion():
		return Loc.t("kein freier Erweiterungsraum")
	var need := int(Upgrades.module(id).get("min_reactor", 0))
	if ship.get_system("reaktor").capacity < need:
		return Loc.t("braucht Reaktor %d") % need
	return ""


func shop_can_buy_module(id: String) -> bool:
	return (shop_goods().modules as Array).has(id) and module_problem(id) == "" and scrap >= module_price(id)


func shop_buy_module(id: String) -> String:
	if not shop_can_buy_module(id):
		return ""
	scrap -= module_price(id)
	ship.install_module(id, int(Upgrades.module(id).get("bars", 1)))
	(shop_goods().modules as Array).erase(id)
	return Loc.t("%s eingebaut") % Loc.t(ShipState.MODULES[id])


func bot_price() -> int:
	return _price(int(Upgrades.module("droiden").get("bot_price", 15)))


## Ersatz für zerstörte Abwehrbots (nur mit Droiden-Bay, höchstens 2).
func shop_can_buy_bot() -> bool:
	return ship.systems.has("droiden") and ship.bot_stock < 2 and scrap >= bot_price()


func shop_buy_bot() -> String:
	if not shop_can_buy_bot():
		return ""
	scrap -= bot_price()
	ship.bot_stock += 1
	return Loc.t("Abwehrbot ersetzt (%d/2)") % ship.bot_stock


# --- Händler als eigener Bildschirm (ShopPanel): direkte Käufe statt Textoptionen ---


func is_shop_open() -> bool:
	return _ctx.get("kind", "") == "shop"


func close_shop() -> void:
	if is_shop_open():
		dialog = {}
		_ctx = {}


## Waren des offenen Händlers: weapons (IDs), perks (IDs), crew ([{name, species}]), battery (bool).
## Die Waren stehen je Händler für den ganzen Sektor fest (auch nach vielen Sprüngen und nach dem
## Laden); Gekauftes ist weg, Perks, die schon an Bord sind, verschwinden aus allen Angeboten.
func shop_goods() -> Dictionary:
	var stock := _stock()
	_stock_extras(stock)
	_stock_modules(stock)
	stock.perks = (stock.perks as Array).filter(func(id: String) -> bool: return not ship.has_perk(id))
	return stock


## Vorräte: [{text, cost, fuel?, hull?, enabled}]
func shop_supplies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for offer in _shop_offers():
		var o: Dictionary = offer.duplicate()
		o["enabled"] = _can_pay(offer.cost) and not (offer.get("needs_damage", false) and ship.hull >= ship.max_hull)
		out.append(o)
	return out


func shop_buy_supply(index: int) -> String:
	var offers := shop_supplies()
	if index < 0 or index >= offers.size() or not offers[index].enabled:
		return ""
	var offer: Dictionary = offers[index]
	_pay(offer.cost)
	var effects := {}
	for key in ["fuel", "hull"]:
		if offer.has(key):
			effects[key] = offer[key]
	return Loc.t("Gekauft: ") + " · ".join(_apply(effects))


func shop_price(base: int) -> int:
	return _price(base)


func weapon_room() -> bool:
	return ship.weapons.size() < ship.weapon_slots() or ship.stored_weapons.size() < Upgrades.weapon_storage()


func shop_can_buy_weapon(index: int) -> bool:
	var goods := shop_goods()
	return index >= 0 and index < goods.weapons.size() and weapon_room() and scrap >= _price(Weapon.price_of(goods.weapons[index]))


func shop_buy_weapon(index: int) -> String:
	if not shop_can_buy_weapon(index):
		return ""
	var goods := shop_goods()
	var id: String = goods.weapons[index]
	_pay({"scrap": _price(Weapon.price_of(id))})
	ship.add_weapon(id)
	goods.weapons.remove_at(index)
	return Loc.t("Gekauft: ") + Weapon.name_of(id)


## Verkauf einer eigenen Waffe (Index über eingebaute und gelagerte, wie all_weapon_ids).
func shop_sell_weapon(index: int) -> String:
	var owned := ship.all_weapon_ids()
	if index < 0 or index >= owned.size() or owned.size() <= 1:
		return ""
	var price := sell_price(owned[index])
	var sold := ship.remove_weapon_at(index)
	scrap += price
	return Loc.t("Verkauft: %s (+%d Rohstoffe)") % [Weapon.name_of(sold), price]


func shop_can_buy_perk(index: int) -> bool:
	var goods := shop_goods()
	return index >= 0 and index < goods.perks.size() and not ship.has_perk(goods.perks[index]) \
		and scrap >= _price(perk_price(goods.perks[index]))


func shop_buy_perk(index: int) -> String:
	if not shop_can_buy_perk(index):
		return ""
	var goods := shop_goods()
	var id: String = goods.perks[index]
	scrap -= _price(perk_price(id))
	grant_perk(ship, id)
	goods.perks.remove_at(index)
	return Loc.t("Eingebaut: ") + Upgrades.perk_name(id)


func shop_can_hire(index: int) -> bool:
	var goods := shop_goods()
	return index >= 0 and index < goods.crew.size() and ship.crew.size() < MAX_CREW \
		and scrap >= _price(Upgrades.crew_price(goods.crew[index].species))


func shop_hire(index: int) -> String:
	if not shop_can_hire(index):
		return ""
	var goods := shop_goods()
	var c: Dictionary = goods.crew[index]
	_pay({"scrap": _price(Upgrades.crew_price(c.species))})
	if not ship.add_crew_anywhere(c.name, c.species):
		return ""
	goods.crew.remove_at(index)
	return Loc.t("%s (%s) kommt an Bord") % [c.name, Species.display_name(c.species)]


func battery_price() -> int:
	return _price(int(Upgrades.defs().get("battery_price", 55)))


func shop_can_buy_battery() -> bool:
	return shop_goods().get("battery", false) and ship.get_system("batterie") == null and _has_free_expansion() and scrap >= battery_price()


func shop_buy_battery() -> String:
	if not shop_can_buy_battery():
		return ""
	scrap -= battery_price()
	ship.install_battery(int(Upgrades.defs().get("battery_bars", 2)))
	shop_goods().battery = false
	return Loc.t("Batterie eingebaut: +%d Energie") % ship.get_system("batterie").capacity


func _has_free_expansion() -> bool:
	for r: Dictionary in ship.layout.rooms:
		if r.system == "" and str(r.id).begins_with("erweiterung"):
			return true
	return false


## Schäden außer der Hülle: beschädigte Systembalken, Lecks und Brände.
func ship_damage_count() -> int:
	return ship.system_damage() + ship.breaches.size() + ship.fires.size()


func _systems_price() -> int:
	var r: Dictionary = rules.get("repair_station", {})
	return ship_damage_count() * int(r.get("price_per_system", 2))


func _repair_offers() -> Array[Dictionary]:
	var r: Dictionary = rules.get("repair_station", {})
	var missing := ship.max_hull - ship.hull
	var broken := ship_damage_count() > 0
	var offers: Array[Dictionary] = []
	if flags.has("kolonie_dank"):
		offers.append({"text": Loc.t("[Kolonie] Komplettreparatur auf Kosten der Gilde"), "cost": {}, "hull_full": true, "systems": true,
			"special": true, "flag_used": "kolonie_dank", "useful": missing > 0 or broken})
	offers.append({"text": Loc.t("Komplettreparatur"), "cost": {"scrap": _repair_price(missing * int(r.get("price_per_hull", 1)) + _systems_price())},
		"hull_full": true, "systems": true, "useful": missing > 0 or broken})
	offers.append({"text": Loc.t("Systeme und Lecks instand setzen"), "cost": {"scrap": _repair_price(_systems_price())}, "systems": true, "useful": broken})
	offers.append({"text": Loc.t("Hülle +%d") % mini(int(r.get("patch_amount", 5)), missing), "cost": {"scrap": _repair_price(int(r.get("patch_price", 5)))},
		"hull": int(r.get("patch_amount", 5)), "useful": missing > 0})
	offers.append({"text": Loc.t("Hülle +%d gegen Treibstoff") % mini(int(r.get("hull_per_fuel", 4)), missing), "cost": {"fuel": 1},
		"hull": int(r.get("hull_per_fuel", 4)), "useful": missing > 0})
	return _warn_last_fuel(offers)


func _open_repair() -> void:
	var text := Loc.t("Eine Reparaturstation mit Werftdock. Die Techniker arbeiten schnell, aber nicht umsonst.")
	var broken := ship_damage_count()
	if broken > 0:
		text += Loc.t(" Schäden an Bord: %d.") % broken
	if flags.has("kolonie_dank"):
		text += Loc.t(" Die Kolonie hat euch angekündigt: Eine Komplettreparatur geht aufs Haus.")
	if _shop_note != "":
		text += "\n\n" + _shop_note
	var choices: Array[Dictionary] = []
	for offer in _repair_offers():
		var label: String = offer.text
		if not offer.cost.is_empty():
			label += " (%s)" % _cost_text(offer.cost)
		choices.append({"text": label, "enabled": _can_pay(offer.cost) and offer.useful, "special": offer.get("special", false)})
	choices.append({"text": Loc.t("Ablegen"), "enabled": true, "special": false})
	dialog = {"title": Loc.t("Reparaturstation"), "text": text, "scene": "station", "choices": choices}
	_ctx = {"kind": "repair"}


func _choose_repair(index: int) -> void:
	var offers := _repair_offers()
	if index >= offers.size():
		dialog = {}
		_ctx = {}
		return
	var offer: Dictionary = offers[index]
	_pay(offer.cost)
	if offer.has("flag_used"):
		flags.erase(offer.flag_used)
	var effects := {}
	for key in ["hull", "hull_full"]:
		if offer.has(key):
			effects[key] = offer[key]
	var parts := _apply(effects)
	if offer.get("systems", false) and ship_damage_count() > 0:
		parts.append(Loc.t("%d Schäden behoben") % ship_damage_count())
		ship.repair_systems()
	_shop_note = Loc.t("Repariert: ") + " · ".join(parts)
	_open_repair()


# --- Kosten und Effekte ---


func _can_pay(cost: Dictionary) -> bool:
	return fuel >= int(cost.get("fuel", 0)) and scrap >= int(cost.get("scrap", 0))


func _pay(cost: Dictionary) -> void:
	fuel -= int(cost.get("fuel", 0))
	scrap -= int(cost.get("scrap", 0))


func _cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	if int(cost.get("scrap", 0)) > 0:
		parts.append(Loc.t("%d Rohstoffe") % int(cost.scrap))
	if int(cost.get("fuel", 0)) > 0:
		parts.append(Loc.t("%d Treibstoff") % int(cost.fuel))
	return ", ".join(parts) if not parts.is_empty() else Loc.t("gratis")


## Wendet Effekte an und liefert sie als kurze Texte („+12 Rohstoffe“, „Hülle −3“ …).
func _apply(effects: Dictionary) -> Array[String]:
	var parts: Array[String] = []
	var s := int(effects.get("scrap", 0))
	if s > 0:
		s = roundi(s * scrap_gain())
	if s != 0:
		scrap = maxi(scrap + s, 0)
		parts.append(Loc.t("%+d Rohstoffe") % s)
	var f := int(effects.get("fuel", 0))
	if f != 0:
		fuel = maxi(fuel + f, 0)
		parts.append(Loc.t("%+d Treibstoff") % f)
	var before := ship.hull
	if effects.get("hull_full", false):
		ship.hull = ship.max_hull
	ship.hull = clampi(ship.hull + int(effects.get("hull", 0)), 0, ship.max_hull)
	if ship.hull != before:
		parts.append(Loc.t("Hülle %+d") % (ship.hull - before))
	if int(effects.get("crew_hp", 0)) != 0 and not ship.crew.is_empty():
		var member: CrewMember = ship.crew[_rng.randi() % ship.crew.size()]
		ship.hurt(member, -float(effects.crew_hp))
		parts.append(Loc.t("%s verletzt") % member.display_name if ship.crew.has(member) else Loc.t("%s ist gestorben") % member.display_name)
	for i in int(effects.get("crew_lose", 0)):
		if ship.crew.is_empty():
			break
		var member: CrewMember = ship.crew[_rng.randi() % ship.crew.size()]
		ship.hurt(member, CrewMember.MAX_HP * 2.0, "ereignis")
		parts.append(Loc.t("%s ist gestorben") % member.display_name)
	for i in int(effects.get("crew_add", 0)):
		if ship.crew.size() >= MAX_CREW:
			parts.append(Loc.t("Kein Platz für weitere Crew"))
			break
		var species: String = effects.get("species", Species.pick(_rng))
		var taken := ship.crew.map(func(m: CrewMember) -> String: return m.display_name)
		var free: Array = (Species.value(species, "names", []) as Array).filter(func(n: String) -> bool: return not taken.has(n))
		var name: String = free[_rng.randi() % free.size()] if not free.is_empty() else Loc.t("Neuling")
		if effects.has("name") and not taken.has(str(effects.name)):
			name = str(effects.name)  # Bekannte Figur (etwa Iyen Thal)
		if ship.add_crew_anywhere(name, species):
			parts.append(Loc.t("%s (%s) kommt an Bord") % [name, Species.display_name(species)])
	if effects.has("weapon") and Weapon.known(str(effects.weapon)):
		var wid := str(effects.weapon)
		if ship.weapons.size() < ship.weapon_slots() or ship.stored_weapons.size() < Upgrades.weapon_storage():
			ship.add_weapon(wid)
			parts.append(Loc.t("Neue Waffe: %s") % Weapon.name_of(wid))
		else:
			scrap += sell_price(wid)
			parts.append(Loc.t("Kein Platz für %s: verkauft (+%d Rohstoffe)") % [Weapon.name_of(wid), sell_price(wid)])
	if effects.has("perk") and not Upgrades.perk(str(effects.perk)).is_empty():
		var pid := str(effects.perk)
		if grant_perk(ship, pid):
			parts.append(Loc.t("Neuer Perk: %s") % Upgrades.perk_name(pid))
		else:
			var refund := roundi(perk_price(pid) / 2.0)
			scrap += refund
			parts.append(Loc.t("%s schon an Bord: verkauft (+%d Rohstoffe)") % [Upgrades.perk_name(pid), refund])
	if effects.has("module") and Upgrades.module(str(effects.module)).size() > 0:
		var mid := str(effects.module)
		if ship.install_module(mid, int(Upgrades.module(mid).get("bars", 1))):
			parts.append(Loc.t("%s eingebaut") % Loc.t(ShipState.MODULES[mid]))
		elif ship.systems.has(mid):
			var refund := roundi(module_price(mid) / 2.0)
			scrap += refund
			parts.append(Loc.t("%s schon an Bord: verkauft (+%d Rohstoffe)") % [Loc.t(ShipState.MODULES[mid]), refund])
		else:
			var refund := roundi(module_price(mid) / 2.0)
			scrap += refund
			parts.append(Loc.t("Kein Platz für %s: verkauft (+%d Rohstoffe)") % [Loc.t(ShipState.MODULES[mid]), refund])
	if effects.has("upgrade"):
		parts.append(_upgrade_effect(str(effects.upgrade)))
	if effects.get("battery", false):
		if ship.install_battery(int(Upgrades.defs().get("battery_bars", 2))):
			parts.append(Loc.t("Batterie eingebaut: +%d Energie") % ship.get_system("batterie").capacity)
		else:
			scrap += 20
			parts.append(Loc.t("Kein Platz für eine Batterie: verkauft (+20 Rohstoffe)"))
	if effects.has("flag"):
		flags[effects.flag] = true
		parts.append(_flag_text(effects.flag))
	if effects.has("quest"):
		parts.append(_start_quest(str(effects.quest)))
	if effects.get("land", false) and mode == MODE_HUNT:
		front += front_step()
		_drop_overrun_quests()
		parts.append(Loc.t("Die Jäger rücken einen Sprung vor"))
	if effects.get("land", false):
		run_log.note("landed", true)
	if effects.get("peace", false):
		cleared[current] = "frieden"  # Verhandelt statt gekämpft: der Gegner zieht ab
		run_log.note("peace", true)
		parts.append(Loc.t("Kein Kampf"))
	for story_id in story_ids(effects):
		if Codex.discover(Codex.KIND_STORY, story_id):
			parts.append(Loc.t("Neu im Lexikon: %s") % Loc.t(str(Codex.story(story_id).get("title", story_id))))
	if effects.has("ending"):
		ending = str(effects.ending)
		result = "geschafft"
	ship.events.clear()  # Todesmeldungen gehören nicht in den nächsten Kampf
	if ship.is_destroyed() or ship.is_crew_dead():
		result = "verloren"
	return parts


## Effekt `upgrade`: ein Balken mehr für ein System an Bord (gratis). Fehlt es oder ist es schon
## voll, gibt es UPGRADE_REFUND Rohstoffe.
const UPGRADE_REFUND := 15


func _upgrade_effect(id: String) -> String:
	var sys := ship.get_system(id)
	var top := int(Upgrades.system_rule(id).get("max", 0))
	if sys != null and sys.capacity < top:
		sys.capacity += 1
		ship._rebalance()
		return Loc.t("%s ausgebaut: Stufe %d") % [SystemInfo.display_name(id), sys.capacity]
	scrap += UPGRADE_REFUND
	return Loc.t("%s schon voll ausgebaut: +%d Rohstoffe") % [SystemInfo.display_name(id), UPGRADE_REFUND]


static func _flag_text(flag: String) -> String:
	match flag:
		"gilde_freund":
			return Loc.t("Gildenbrief: Händler billiger")
		"kolonie_dank":
			return Loc.t("Dank der Kolonie: Gratisreparatur in der Reparaturstation")
		"ruf_schlecht":
			return Loc.t("Schlechter Ruf: Händler teurer")
	return Loc.t("Ansehen gewonnen")


# --- Gegner ---


## Fortschritt für die Gegnerstufe: Lage auf der Karte plus Sektor.
func _depth(column: int) -> int:
	return maxi(column + (sector - 1) * int(_enemy_table.get("depth_per_sector", 3)) + int(difficulty().get("enemy_depth", 0)), 0)


func _stage_for(depth: int) -> Dictionary:
	var stage := {}
	for s: Dictionary in _enemy_table.get("stages", []):
		if depth >= int(s.get("from_jump", 0)):
			stage = s
	return stage


## Welcher Gegner am Knoten wartet: {ship (Pfad), name, hull_bonus}. Pro Knoten fest,
## damit ein neu geladener Kampf denselben Gegner zeigt. Hinter der Front sind es die Jäger.
func enemy_spec(id := -1) -> Dictionary:
	if id < 0:
		id = current
	if id == current and not scripted_enemy.is_empty():
		return scripted_enemy.duplicate()
	var n := map.node(id)
	var per_sector := (sector - 1) * int(_enemy_table.get("hull_per_sector", 0)) + int(difficulty().get("enemy_hull", 0))
	if id == current and hunter_battle:
		var hunter: Dictionary = _enemy_table.get("hunter", {})
		var extra := maxi(jumps - hunt_jumps(), 0) * int(hunter.get("hull_per_late_jump", 0))
		var armed: bool = sector >= int(hunter.get("weapons_from_sector", 99))
		return {
			"ship": SHIPS_DIR % hunter.get("ship", "jaeger_fregatte"),
			"name": hunter.get("name", ""),
			"hull_bonus": int(hunter.get("hull_bonus", 0)) + per_sector + extra,
			"weapons": hunter.get("weapons", []) if armed else [],
			"shield_bonus": 0,
			"hunter": true,
			"boarding": _boarding_spec(str(hunter.get("ship", "")), 0, false, true),
		}
	if n.type == "boss" and not (id == current and pending_battle.has(id)):  # Ereigniskampf am Ausgang: kein Boss
		var boss := boss_def()
		var table: Dictionary = _enemy_table.get("boss", {})
		var above := maxi(sector - int(boss.get("sector", sector)), 0)  # Endlos: Sektoren über dem eigenen
		var cycles := (sector - 1) / maxi(boss_list().size(), 1)
		return {
			"ship": SHIPS_DIR % boss.get("ship", "piraten_kutter_schwer"),
			"name": boss.get("name", ""),
			"hull_bonus": int(boss.get("hull_bonus", 0)) + above * int(table.get("hull_per_sector", 0)) + int(difficulty().get("enemy_hull", 0)),
			"weapons": boss.get("weapons", []),
			"shield_bonus": int(boss.get("shield_bonus", 0)) + cycles * int(table.get("shield_per_cycle", 0)) + int(difficulty().get("boss_shield_bonus", 0)),
			"boarding": _boarding_spec(str(boss.get("ship", "")), 0, true, false),
			"boss": boss,
		}
	var elite := is_elite(id) and not (id == current and pending_battle.has(id))
	var elite_def: Dictionary = _enemy_table.get("elite", {}) if elite else {}
	var depth := _depth(n.column) + int(elite_def.get("depth_bonus", 0))
	var stage := _stage_for(depth)
	var pool: Array = stage.get("pool", [["piraten_kutter", 1.0]])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, id])
	var total := 0.0
	for entry: Array in pool:
		total += float(entry[1])
	var roll := rng.randf() * total
	var pick: String = pool[0][0]
	for entry: Array in pool:
		roll -= float(entry[1])
		if roll <= 0.0:
			pick = entry[0]
			break
	var spec := {"ship": SHIPS_DIR % pick, "name": "", "hull_bonus": int(stage.get("hull_bonus", 0)) + per_sector,
		"weapons": stage.get("weapons", []), "shield_bonus": int(stage.get("shield_bonus", 0)),
		"boarding": _boarding_spec(pick, depth, false, false)}
	if elite:
		spec.hull_bonus += int(elite_def.get("hull_bonus", 0)) + sector * int(elite_def.get("hull_per_sector", 0))
		spec.shield_bonus += int(elite_def.get("shield_bonus", 0))
		spec["elite"] = true
	return spec


## Knoten mit Elite-Gegner (data/enemies.json: elite). Pro Sektor fest aus dem Seed, nicht gespeichert.
func elite_ids() -> Array[int]:
	var out: Array[int] = []
	var e: Dictionary = _enemy_table.get("elite", {})
	if e.is_empty() or not (e.get("modes", []) as Array).has(mode) or map == null:
		return out
	var candidates: Array[int] = []
	for n: Dictionary in map.nodes:
		if n.type == "kampf" and int(n.column) >= int(e.get("from_column", 2)):
			candidates.append(n.id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, "elite"])
	var want := mini(int(e.get("per_sector", 2)) + (sector - 1) / maxi(int(e.get("extra_every", 3)), 1), int(e.get("max", 4)))
	while out.size() < want and not candidates.is_empty():
		out.append(candidates.pop_at(rng.randi() % candidates.size()))
	return out


func is_elite(id: int) -> bool:
	return elite_ids().has(id)


## Alle Bosse (data/enemies.json: boss.list), einer je Sektor.
func boss_list() -> Array:
	return (_enemy_table.get("boss", {}) as Dictionary).get("list", [])


## Boss dieses Sektors: Jagd Sektor 1–4 der Reihe nach, Endlos reihum. Leer, falls keiner definiert ist.
func boss_def(for_sector := -1) -> Dictionary:
	var list := boss_list()
	if list.is_empty():
		return {}
	var s := sector if for_sector < 0 else for_sector
	return list[(s - 1) % list.size()]


## Baut das Gegnerschiff für den Knoten samt Besatzung (Kapitänin, Schütze, Mechaniker).
func create_enemy(id := -1) -> ShipState:
	if id < 0:
		id = current
	var spec := enemy_spec(id)
	var layout := ShipLayout.load_json(spec.ship)
	var rooms_rng := RandomNumberGenerator.new()
	rooms_rng.seed = hash([seed_value, sector, id, hunter_battle, "raeume"])
	layout.shuffle_systems(rooms_rng)
	for error in layout.validate():
		push_error("%s: %s" % [spec.ship, error])
	if spec.name != "":
		layout.display_name = spec.name
	_last_enemy = layout.display_name
	var enemy := ShipState.new(layout)
	enemy.auto_retreat = false  # die Gegner-KI stellt ihre Leute selbst auf
	enemy.max_hull += spec.hull_bonus
	enemy.hull = enemy.max_hull
	enemy.repair_speed = float(_enemy_table.get("repair_speed", 1.0)) * float(difficulty().get("enemy_repair_speed", 1.0))
	_arm_enemy(enemy, spec.get("weapons", []), int(spec.get("shield_bonus", 0)))
	var crew_rng := RandomNumberGenerator.new()
	crew_rng.seed = hash([seed_value, sector, id, hunter_battle, "crew"])
	var pool: Array = (_enemy_table.get("crew", {}) as Dictionary).get("hunters" if spec.get("hunter", false) else "pirates", [["mensch", 1]])
	var taken := {}
	for member in ship.crew:
		taken[member.display_name] = true
	for system in ["cockpit", "waffen", "schilde"]:
		var console: Vector2i = layout.console_of(layout.room_index_by_id(system))
		var species := _pick_weighted(pool, crew_rng)
		enemy.add_crew(_enemy_name(species, taken, crew_rng), species, console, {system: 1.0})
	equip_boarding(enemy, spec.get("boarding", {}), pool, crew_rng, taken)
	return enemy


## Entern für ein Gegnerschiff einrichten: Teleporter in den Raum mit der ID "teleporter" (mit
## einem Balken Reaktor dazu) und party × waves Enterer, die dort warten.
static func equip_boarding(enemy: ShipState, boarding: Dictionary, pool: Array, rng: RandomNumberGenerator, taken: Dictionary) -> void:
	enemy.boarding = boarding
	var layout := enemy.layout
	var tele_room := layout.room_index_by_id("teleporter")
	if int(boarding.get("waves", 0)) <= 0 or tele_room < 0:
		return
	layout.rooms[tele_room].system = "teleporter"
	layout.rooms[tele_room].name = "Teleporter"  # i18n
	var sys := ShipSystem.new("teleporter", 1)
	sys.wanted = 1
	enemy.systems["teleporter"] = sys
	enemy.get_system("reaktor").capacity += 1
	enemy._rebalance()
	var tiles := layout.room_tiles(tele_room)
	for i in int(boarding.get("party", 2)) * int(boarding.get("waves", 1)):
		var species := _pick_weighted(pool, rng)
		var member := enemy.add_crew(_enemy_name(species, taken, rng), species, tiles[i % tiles.size()])
		enemy.boarders.append(member)


## Wer entert an diesem Knoten? {party, waves, self_destruct} oder leer (siehe enemies.json: boarding).
func _boarding_spec(ship_id: String, depth: int, boss: bool, hunter: bool) -> Dictionary:
	var b: Dictionary = _enemy_table.get("boarding", {})
	var out := {}
	if hunter:
		return {"self_destruct": true, "waves": 0}
	if boss:
		if sector >= int(b.get("boss_from_sector", 99)):
			out = {"party": int(b.get("party", 2)) + (1 if sector >= int(b.get("boss_large_from_sector", 99)) else 0),
				"waves": maxi(int(b.get("boss_waves", 1)) + int(difficulty().get("boss_boarding_waves", 0)), 1)}
		out["self_destruct"] = true
		if not out.has("waves"):
			out["waves"] = 0
		return out
	var from := int((b.get("ships", {}) as Dictionary).get(ship_id, -1))
	if from < 0 or depth < from:
		return {}
	return {"party": int(b.get("party_large", 3)) if depth >= int(b.get("large_from_depth", 99)) else int(b.get("party", 2)),
		"waves": 1}


static func _pick_weighted(pool: Array, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for entry: Array in pool:
		total += float(entry[1])
	var roll := rng.randf() * total
	for entry: Array in pool:
		roll -= float(entry[1])
		if roll <= 0.0:
			return str(entry[0])
	return str(pool[0][0]) if not pool.is_empty() else Species.DEFAULT


## Name für Gegner-Crew aus der Namensliste der Spezies (keiner doppelt, auch nicht in der eigenen Crew).
static func _enemy_name(species: String, taken: Dictionary, rng: RandomNumberGenerator) -> String:
	var names: Array = (Species.value(species, "names", []) as Array).filter(func(n: String) -> bool: return not taken.has(n))
	var picked: String = names[rng.randi() % names.size()] if not names.is_empty() else "%s %d" % [Species.display_name(species), taken.size() + 1]
	taken[picked] = true
	return picked


## Tiefer im Universum: zusätzliche Waffen und Schildbalken. Reaktor und Waffensystem wachsen mit,
## damit alles Energie hat.
static func _arm_enemy(enemy: ShipState, weapons: Array, shield_bonus: int) -> void:
	var reactor := enemy.get_system("reaktor")
	for id: Variant in weapons:
		if not Weapon.known(str(id)):
			continue
		var w := Weapon.create(str(id))
		w.wanted = true
		enemy.weapons.append(w)
		enemy.get_system("waffen").capacity += w.cost
		reactor.capacity += w.cost
	var shields := enemy.get_system("schilde")
	if shield_bonus > 0 and shields:
		shields.capacity += shield_bonus
		shields.wanted += shield_bonus
		reactor.capacity += shield_bonus
	enemy._rebalance()
	enemy.shield_layers = enemy.max_shield_layers()


# --- Schiffsausbau (Knopf SCHIFF, nur außerhalb des Kampfs) ---


## Ausbauen geht nur ohne Kampf, ohne offenen Dialog und solange der Run läuft.
func can_refit() -> bool:
	return result == "" and not ship.in_combat and dialog.is_empty() and away.is_empty()


## Preis für den nächsten Balken eines Systems; -1, wenn es nicht ausbaubar oder schon voll ist.
func system_upgrade_price(id: String) -> int:
	var rule := Upgrades.system_rule(id)
	var sys := ship.get_system(id)
	if rule.is_empty() or sys == null or sys.capacity >= int(rule.get("max", 0)):
		return -1
	var start := int(ship.layout.stats.get("reactor", sys.capacity)) if id == "reaktor" \
		else int((ship.layout.stats.get("systems", {}) as Dictionary).get(id, 0 if ShipState.MODULES.has(id) else sys.capacity))
	return int(rule.get("base", 20)) + int(rule.get("step", 10)) * maxi(sys.capacity - start, 0)


func can_upgrade_system(id: String) -> bool:
	var price := system_upgrade_price(id)
	return can_refit() and price >= 0 and scrap >= price


## Ein Balken mehr. Neue Reaktorleistung ist sofort frei; Energie verteilt der Spieler selbst.
func upgrade_system(id: String) -> bool:
	if not can_upgrade_system(id):
		return false
	scrap -= system_upgrade_price(id)
	ship.get_system(id).capacity += 1
	ship._rebalance()
	return true


## Module, die sich im Schiffsausbau kaufen lassen (upgrades.json: modules.*.refit_price), ab ihrem
## from_sector. Händler bleiben günstiger.
func refit_modules() -> Array[String]:
	var out: Array[String] = []
	for id in Upgrades.module_ids():
		var m := Upgrades.module(id)
		if m.has("refit_price") and not ship.systems.has(id):
			out.append(id)
	return out


func refit_module_price(id: String) -> int:
	return int(Upgrades.module(id).get("refit_price", -1))


## Warum das Modul im Schiffsausbau nicht geht ("" = es geht, abgesehen vom Preis).
func refit_module_problem(id: String) -> String:
	var from := int(Upgrades.module(id).get("from_sector", 1))
	if sector < from:
		return Loc.t("ab Sektor %d") % from
	return module_problem(id)


func can_refit_module(id: String) -> bool:
	return can_refit() and refit_module_price(id) >= 0 and refit_module_problem(id) == "" and scrap >= refit_module_price(id)


func refit_module(id: String) -> bool:
	if not can_refit_module(id):
		return false
	scrap -= refit_module_price(id)
	return ship.install_module(id, int(Upgrades.module(id).get("bars", 1)))


func perk_price(id: String) -> int:
	return int(Upgrades.perk(id).get("price", 30))


func can_buy_perk(id: String) -> bool:
	return can_refit() and not Upgrades.perk(id).is_empty() and not ship.has_perk(id) and scrap >= perk_price(id)


func buy_perk(id: String) -> bool:
	if not can_buy_perk(id):
		return false
	scrap -= perk_price(id)
	return grant_perk(ship, id)


# --- Planeten: Ereignisketten mit begehbaren Stufen ---

## Planeten je Sektor (sichtbar auf der Karte wie Händler) und Rohstoffe je Fundstück auf der Karte.
const PLANETS_PER_SECTOR := 2
const PLANET_FIND_SCRAP := 3


## Macht aus PLANETS_PER_SECTOR Ereignis- oder Leer-Knoten Planeten (einer links, einer rechts der
## Mitte) und gibt ihnen den Anfang einer Planeten-Ereigniskette (Pool „planet“). Eigener Zufall,
## damit die übrige Karte und die Ereignisse gleich bleiben.
func _place_planets() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, "planet"])
	var used := {}
	for half in PLANETS_PER_SECTOR:
		var lo := float(half) / PLANETS_PER_SECTOR
		var hi := float(half + 1) / PLANETS_PER_SECTOR
		var options: Array[int] = []
		for n in map.nodes:
			if n.type in ["ereignis", "leer"] and n.pos.x >= lo and n.pos.x < hi and n.id != current:
				options.append(n.id)
		var chain := events.pick("planet", rng, used)
		if options.is_empty() or chain == "":
			continue
		var id: int = options[rng.randi() % options.size()]
		map.nodes[id].type = "planet"
		node_events[id] = chain
		used[chain] = true


## Begegnungen (data/run.json, encounters): Manche leeren Systeme haben ein fremdes Schiff (Pool
## „begegnung“: Durchreisende, Patrouillen, Händler; meist friedlich, manchmal mit Verhandlung, die
## im Kampf enden kann). Manche Kampfknoten beginnen mit einem Funkspruch (Pool „verhandlung“):
## Erst wird geredet, Effekt `peace` erspart den Kampf, sonst greift der Gegner am Knoten an. Nie an
## Elite-Knoten, am Start oder im Prolog (dort sind die Nachbarn fest leer). Eigener Zufall, damit
## Karte, Ereignisse und Planeten gleich bleiben.
func _place_encounters() -> void:
	var cfg: Dictionary = rules.get("encounters", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, "begegnung"])
	var used := {}
	var elite := elite_ids()
	for n in map.nodes:
		if n.id == current or node_events.has(n.id):
			continue
		var pool := ""
		var chance := 0.0
		if n.type == "leer":
			pool = "begegnung"
			chance = float(cfg.get("empty_chance", 0.0))
		elif n.type == "kampf" and not elite.has(n.id):
			pool = "verhandlung"
			chance = float(cfg.get("battle_chance", 0.0))
		if pool == "" or rng.randf() >= chance:
			continue
		var id := events.pick(pool, rng, used)
		if id != "":
			node_events[n.id] = id
			used[id] = true


## Story-Fragmente eines Effekts (`story`: eine ID oder eine Liste).
static func story_ids(effects: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var value: Variant = effects.get("story", [])
	for sid: Variant in (value if typeof(value) == TYPE_ARRAY else [value]):
		if str(sid) != "":
			result.append(str(sid))
	return result


## Faltkern-Ereignis (Pool „faltkern“): In jedem Sektor der Jagd liegt genau eines auf einem
## Ereignisknoten. Infrage kommen die mit from_sector <= Sektor (<= to_sector, falls gesetzt);
## bevorzugt die, die noch ein unbekanntes Story-Fragment freischalten können. Eigener Zufall.
func _place_faltkern() -> void:
	if mode != MODE_HUNT:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, "faltkern"])
	var nodes: Array[int] = []
	for n in map.nodes:
		if n.type == "ereignis" and n.id != current:
			nodes.append(n.id)
	var id := pick_faltkern(sector, rng)
	if nodes.is_empty() or id == "":
		return
	node_events[nodes[rng.randi() % nodes.size()]] = id


## Wählt das Faltkern-Ereignis für einen Sektor (siehe _place_faltkern).
func pick_faltkern(for_sector: int, rng: RandomNumberGenerator) -> String:
	var fits: Array[String] = []
	var fresh: Array[String] = []
	for id in events.ids_in_pool("faltkern"):
		var e := events.get_event(id)
		if for_sector < int(e.get("from_sector", 1)) or for_sector > int(e.get("to_sector", 99)):
			continue
		fits.append(id)
		for sid in events.story_reveals(id):
			if not Codex.is_known(Codex.KIND_STORY, sid):
				fresh.append(id)
				break
	var options := fresh if not fresh.is_empty() else fits
	return options[rng.randi() % options.size()] if not options.is_empty() else ""


## Ankunft im neuen Sektor: mit encounters.sector_chance wartet am Startpunkt ein fremdes Schiff
## (Pool „begegnung“, keines, das schon auf dieser Karte liegt).
func _sector_encounter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, sector, "ankunft"])
	if result != "" or rng.randf() >= float(rules.get("encounters", {}).get("sector_chance", 0.0)):
		return
	var used := {}
	for id: int in node_events:
		used[node_events[id]] = true
	var event := events.pick("begegnung", rng, used)
	if event != "":
		_open_event(event)


## Außenteam starten: Die Karte entsteht per Seed aus Bausteinen (PlanetState.generate). Jede Karte
## hat ein Mittelstück mehr, als die Kette nennt (EXTRA_PLANET_BLOCKS).
const EXTRA_PLANET_BLOCKS := 1
func _start_away(walk: Dictionary, title: String) -> void:
	away = {"title": title, "seed": hash([seed_value, sector, current, total_jumps, title]),
		"middle": clampi(int(walk.get("middle", 2)), 1, 3) + EXTRA_PLANET_BLOCKS, "goal": str(walk.get("goal", "")),
		"next": str(walk.get("next", "")), "fail": str(walk.get("fail", walk.get("next", "")))}


## Erzeugt die Planetenkarte des laufenden Außeneinsatzes.
func away_planet() -> PlanetState:
	if away.is_empty():
		return null
	var p := PlanetState.generate(int(away.seed), int(away.middle), PlanetState.BLOCKS_PATH, str(away.goal))
	p.display_name = str(away.title)
	return p


## Außeneinsatz beendet. `hp`: Name -> Lebenspunkte des Teams am Ende (<= 0 = gestorben);
## `found`: aufgehobene Fundstücke. Verletzungen und Tote kommen an Bord an, danach geht die Kette
## mit `next` (Erfolg) bzw. `fail` weiter; die Folgen stehen über dem Text.
func finish_away(success: bool, hp: Dictionary, found := 0) -> void:
	if away.is_empty():
		return
	var parts: Array[String] = []
	for member: CrewMember in ship.crew.duplicate():
		if not hp.has(member.display_name):
			continue
		var left := float(hp[member.display_name])
		if left <= 0.0:
			ship.hurt(member, member.hp + CrewMember.MAX_HP * 2.0, "aussenteam")
			parts.append(Loc.t("%s ist gestorben") % member.display_name)
		elif left < member.hp - 0.5:
			parts.append(Loc.t("%s verletzt (%d LP)") % [member.display_name, roundi(left)])
			member.hp = left
	if found > 0:
		var s := roundi(found * PLANET_FIND_SCRAP * scrap_gain())
		scrap += s
		parts.append(Loc.t("Fundstücke: %+d Rohstoffe") % s)
	run_log.note("away", {"success": success, "found": found, "team": hp.size(),
		"dead": hp.values().filter(func(v: Variant) -> bool: return float(v) <= 0.0).size()})
	ship.events.clear()
	var next := str(away.next if success else away.fail)
	away = {}
	if ship.is_crew_dead():
		result = "verloren"
		return
	_open_event(next)
	if not parts.is_empty() and not dialog.is_empty():
		dialog.text = " · ".join(parts) + "\n\n" + str(dialog.text)


## Run vorbei: Protokoll abschließen und (außer im Tutorial) nach user://runlogs/ schreiben.
## Gibt den Dateipfad zurück ("" = nicht geschrieben).
func finish_log(write := true) -> String:
	var why := ""
	if result == "geschafft":
		why = "alle Sektoren geschafft"
	elif ship.is_crew_dead():
		why = "Crew tot"
	elif ship.is_destroyed():
		var last: Dictionary = run_log.entries.back() if not run_log.entries.is_empty() else {}
		var battles: Array = last.get("battles", [])
		why = "Hülle zerstört" + (" (%s)" % str(battles.back().enemy) if not battles.is_empty() else "")
	else:
		why = result
	run_log.finish(self, why)
	return run_log.write() if write else ""
