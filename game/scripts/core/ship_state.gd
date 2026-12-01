class_name ShipState
extends RefCounted
## Zustand eines Schiffs im Spiel: Layout, Crew, Hülle, Systeme, Energie und Waffen.
## Weiß nichts von Bildschirm oder Eingabe.
##
## Energie: Der Reaktor liefert eine feste Zahl Balken (minus Reaktorschaden). Jedes System
## bekommt höchstens, was der Spieler wünscht und was heil ist. Reicht der Reaktor nicht,
## werden die Systeme in POWER_PRIORITY-Reihenfolge versorgt. Nach einer Reparatur kehrt
## die gewünschte Energie von selbst zurück, sofern noch Reaktorleistung frei ist.
##
## Arbeit im Raum: Wer (stehend) in einem Raum ist, löscht zuerst Feuer, flickt dann
## Hüllenbrüche und repariert zuletzt das System des Raums.
##
## Sauerstoff je Raum (0..1): Die Lebenserhaltung füllt nach. Feuer verbraucht ihn,
## Hüllenbrüche und offene Luftschleusen lassen ihn entweichen, offene Türen gleichen
## zwischen Nachbarräumen aus. Unter O2_LOW erstickt die Crew, unter FIRE_DIE_O2 geht Feuer aus.
##
## Rückzug aus schlechter Luft (auto_retreat, nur das Spielerschiff): Wer steht, nicht kämpft und in
## einem Raum unter O2_RETREAT ist, geht von selbst in den nächsten Raum mit mindestens O2_SAFE Luft
## (ohne Feuer) und merkt sich seinen Platz. Hat der alte Raum wieder O2_RETURN, geht er zurück.
## Ein Leck im eigenen Raum flickt er zu Ende, solange er über PATCH_UNTIL_HP seiner Lebenspunkte ist.
## Ein eigener Befehl in einen Raum unter O2_RETURN geht vor (z. B. ein Leck flicken): Die Person
## bleibt dort, bis sie den Raum verlässt oder die Luft wieder O2_RETURN erreicht.
## Beginnt eine Person zu ersticken (ohne gerade hinauszugehen), meldet das Ereignis `suffocating`.
##
## Feuer (je Kachel): breitet sich bei genug Sauerstoff aus (im Raum und durch offene Türen),
## beschädigt das System im Raum und verletzt Crew.
##
## Sprungantrieb: Mit Energie im Antrieb und einer Person im Cockpit lädt der Sprung
## (JUMP_TIME Sekunden je Balken Antrieb geteilt). Voll geladen kann das Schiff fliehen.
## Außerhalb des Kampfs (in_combat = false) lädt er schneller (PEACE_JUMP_TIME, geteilt durch
## 1 + Balken Antrieb); Waffen laden dann nicht. Springen geht immer nur mit Energie im Antrieb
## und besetztem Cockpit.
##
## Treffer: Die Hülle verliert immer Punkte. Das System im Raum nimmt nur mit der
## Systemchance der Waffe Schaden (data/weapons.json: system), Feuer und Hüllenbrüche ebenso
## (fire, breach). So fallen Räume nicht bei jedem Treffer aus.
##
## Spezies (data/species.json): Lebenspunkte, Tempo, Reparatur, Feuer- und Luftbedarf,
## Medbay-Heilung und Konsolenboni hängen an der Spezies der Person.
##
## Türen sind anfangs zu. Die eigene Crew läuft trotzdem hindurch; Luft und Feuer nicht.
##
## Enterer (intruders): feindliche Crew an Bord dieses Schiffs. Stehen Crew und Enterer im selben
## Raum, kämpfen sie (CrewMember.melee_dps, jeder greift den Gegner mit den wenigsten LP an).
## Wer kämpft, löscht, flickt, repariert und bedient keine Konsole. Geschlossene Türen müssen
## Enterer erst aufbrechen (DOOR_BREAK_TIME je Türstufe); danach steht die Tür offen und lässt
## sich wieder schließen. Feuer, Luftmangel und Treffer verletzen Enterer wie die eigene Crew,
## die Medbay heilt sie nicht.
##
## Enterer ohne Gegner im Raum sabotieren (Entern Schritt 2): Steht ein Enterer in einem Raum mit
## heilem System, beschädigt er es um eine Stufe je SABOTAGE_TIME Sekunden. Ist das System zerstört
## (oder hat der Raum keins), zieht er zum nächsten Raum mit heilem System weiter. Das gilt in beide
## Richtungen: Gegner-Enterkommandos auf dem eigenen Schiff und die eigene Crew auf dem Gegnerschiff.
## `away` sind eigene Leute, die gerade drüben sind (dort in `intruders`).
##
## Module in Erweiterungsräumen (install_module): Batterie, Teleporter, Droiden-Bay. Die Droiden-Bay
## schickt je Energiebalken einen Bot (`bots`) los, im Kampf und danach. Sind Enterer an Bord, kämpfen
## die Bots gegen sie (Abwehrbots). Sonst arbeiten sie als Reparaturbots: Sie fliegen in Räume mit
## Feuer, Leck oder beschädigtem System (am liebsten dorthin, wo niemand von der Crew ist), löschen,
## flicken und reparieren dort mit BOT_REPAIR (langsamer als Crew) und kehren ohne Arbeit in die Bay
## zurück. Bots atmen nicht und brennen nicht. Zerstörte Bots fehlen, bis neue gekauft werden
## (`bot_stock`).
##
## Konsolenregel (Räume mit Konsole, siehe data/ships/*.json):
## 1. Ist die Konsole frei, setzt sich die erfahrenste Person im Raum hin.
## 2. Sitzt dort jemand weniger Erfahrenes, tauschen beide den Platz,
##    außer diese Person wurde ausdrücklich an die Konsole geschickt.
## 3. Wer an der Konsole sitzt, sammelt Erfahrung im System des Raums.
## 4. Wer löscht, flickt oder repariert, sammelt Erfahrung in "reparatur" und arbeitet danach
##    schneller (CrewMember.REPAIR_LEVEL_BONUS je Stufe).

## Erfahrung an Konsolen: 1 Stufe in 2 Minuten (Mensch lernt 25 % schneller).
const XP_PER_SECOND := 1.0 / 120.0
## Erfahrung beim Löschen, Flicken und Reparieren (Fertigkeit "reparatur"): 1 Stufe je Minute Arbeit.
const REPAIR_XP_PER_SECOND := 1.0 / 60.0
const POWER_PRIORITY := ["lebenserhaltung", "schilde", "waffen", "antrieb", "sensoren", "medbay"]
## Sekunden je Schildschicht ohne Besatzung an der Konsole (je Schiff änderbar: shield_recharge im JSON).
const SHIELD_RECHARGE := 3.0
## Bonus für eine besetzte Konsole und je Erfahrungsstufe (Ladezeit, Ausweichen).
const OPERATOR_BONUS := 0.1
const LEVEL_BONUS := 0.05
const EVASION_PER_ENGINE_BAR := 0.08
const MAX_EVASION := 0.6
## Sauerstoff je Sekunde und Raum nach Stufe der Lebenserhaltung (Index = Balken mit Energie).
## Abzüglich O2_DRAIN füllt Stufe 1 einen leeren Raum in 25 s, Stufe 2 in 11 s, Stufe 3 in 7 s.
## Stufe 3 hält ein Leck gerade so (0,15) und verliert an offener Schleuse nur 0,03 je Sekunde.
const O2_REFILL_BY_LEVEL := [0.0, 0.05, 0.10, 0.16]
## Verbrauch je Sekunde und Raum (Atmen, Kleinstlecks): fällt die Lebenserhaltung aus, wird die
## Luft langsam knapp, 1 % je Sekunde (nach 90 s erstickt die Crew).
const O2_DRAIN := 0.01
const O2_LOW := 0.1
const O2_FIRE_USE := 0.015
const O2_BREACH_LEAK := 0.15
## Offene Luftschleuse (Vakuum): etwas stärker als ein Leck.
const O2_VENT := 0.18
const O2_FLOW := 2.0
const FIRE_SPREAD := 0.06  # Wahrscheinlichkeit je Feuer und Sekunde
const FIRE_MIN_O2 := 0.25  # darunter breitet sich Feuer nicht aus
const FIRE_DIE_O2 := 0.12  # darunter erlischt Feuer
const FIRE_BURNOUT := 0.4
const FIRE_GROWTH := 0.2
const FIRE_SYSTEM_DAMAGE := 0.08  # Balken je Sekunde und Feuer
const EXTINGUISH := 0.7  # Löschen je Person und Sekunde
const BREACH_REPAIR_TIME := 5.0
const HP_FIRE_TILE := 5.0
const HP_FIRE_ROOM := 1.5
## Lebenspunkte je Sekunde unter O2_LOW: Ein Mensch (100 LP) hält gut 33 s durch.
const HP_SUFFOCATE := 3.0
## Darunter verlässt Crew den Raum von selbst (etwas über O2_LOW, damit sie meist ohne Schaden
## hinauskommt).
const O2_RETREAT := 0.15
## So viel Luft braucht ein Raum, damit Crew dorthin ausweicht.
const O2_SAFE := 0.3
## Ab so viel Luft kehrt ausgewichene Crew zurück; darunter gilt ein eigener Befehl in den Raum als
## Absicht (Rückzug aus).
const O2_RETURN := 0.5
## Wer im Raum ein Leck flickt, bleibt trotz schlechter Luft, solange er über diesem Anteil seiner
## Lebenspunkte ist (Flicken dauert BREACH_REPAIR_TIME, Ersticken bis zur Hälfte gut 16 s).
const PATCH_UNTIL_HP := 0.5
## Sekunden zwischen zwei Suchen nach einem Ausweichraum, wenn keiner gefunden wurde.
const RETREAT_RETRY := 1.0
const HP_PER_HIT := 15.0
const HEAL_PER_LEVEL := 6.0
## Sekunden bis zum Sprung bei einem Balken Antrieb; zwei Balken laden doppelt so schnell.
const JUMP_TIME := 40.0
## Außerhalb des Kampfs: Sekunden ohne Energie im Antrieb, geteilt durch 1 + Balken.
const PEACE_JUMP_TIME := 15.0
## Sekunden, die ein Enterer je Türstufe zum Aufbrechen einer geschlossenen Tür braucht.
const DOOR_BREAK_TIME := 4.0
## Sekunden, die ein Enterer für eine Stufe Systemschaden braucht.
const SABOTAGE_TIME := 4.0
## Module für Erweiterungsräume: System-ID -> Raumname.
const MODULES := {
	"batterie": "Batterie",  # i18n
	"teleporter": "Teleporter",  # i18n
	"droiden": "Droiden-Bay",  # i18n
}
## Abwehrbots: Lebenspunkte und Kampfwert (wie CrewMember.melee).
const BOT_HP := 60.0
const BOT_MELEE := 3.0
const BOT_NAME := "Abwehrbot"  # i18n
## Arbeitstempo eines Bots beim Löschen, Flicken und Reparieren (Crew ohne Erfahrung = 1).
const BOT_REPAIR := 0.5
## Reihenfolge, in der Enterer Systeme angreifen, wenn mehrere gleich weit weg sind.
const SABOTAGE_PRIORITY := ["waffen", "schilde", "reaktor", "teleporter", "antrieb", "cockpit", "lebenserhaltung",
	"medbay", "sensoren", "droiden", "batterie"]

var layout: ShipLayout
var crew: Array[CrewMember] = []
var hull := 0
var max_hull := 0
var systems: Dictionary = {}  # System-ID -> ShipSystem
var weapons: Array[Weapon] = []
## Ausgebaute Waffen im Lager (IDs); sie feuern nicht, bis sie wieder eingebaut sind.
var stored_weapons: Array[String] = []
## Gekaufte Perks (IDs aus data/upgrades.json), Wirkung über perk_value.
var perks: Array[String] = []
var shield_layers := 0
var shield_progress := 0.0
## Sekunden je Schildschicht (aus `shield_recharge` im Schiffs-JSON, sonst SHIELD_RECHARGE).
var shield_recharge := SHIELD_RECHARGE
## Tempo beim Löschen, Flicken und Reparieren (Gegner: repair_speed aus data/enemies.json).
var repair_speed := 1.0
## Faktor auf Hüllenschaden durch Treffer, nur für den laufenden Kampf (Schwierigkeit, gegen die
## Jäger; siehe RunState.hull_damage_factor). end_combat setzt ihn zurück.
var hull_damage_factor := 1.0
var oxygen: Array[float] = []  # je Raum
## Reparaturtempo je System im letzten Schritt (Summe der Arbeitstempi, 1 = ein Mensch ohne
## Erfahrung); für die Sekundenanzeige am Raum.
var repair_rates := {}
var fires: Dictionary = {}  # Kachel -> Stärke (0..1)
var breaches: Dictionary = {}  # Kachel -> Reparaturfortschritt (0..1)
var door_open: Dictionary = {}  # Türschlüssel -> true, fehlt = zu
var airlock_open: Array[bool] = []
## Wahrscheinlichkeit für Feuer bzw. Hüllenbruch bei einem Treffer.
var fire_chance := 0.3
var breach_chance := 0.1
var rng := RandomNumberGenerator.new()
var had_crew := false
## Ladestand des Sprungantriebs (0..1).
var jump_charge := 0.0
## Im Kampf: Sprung lädt langsam, Waffen laden. Außerhalb: Sprung lädt schnell, Waffen nicht.
var in_combat := true
var _fire_damage := {}  # System-ID -> Fortschritt bis zum nächsten Brandschaden
## Feindliche Crew an Bord (Enterkommando).
var intruders: Array[CrewMember] = []
## Wer gerade im Nahkampf ist (Crew und Enterer) -> true.
var _fighting := {}
## Türschlüssel -> Sekunden, die Enterer schon an dieser Tür arbeiten.
var _door_break := {}
## Eigene Leute, die gerade auf dem anderen Schiff sind (dort als Enterer).
var away: Array[CrewMember] = []
## Abwehrbots an Bord (aus der Droiden-Bay) und wie viele das Schiff besitzt.
var bots: Array[CrewMember] = []
var bot_stock := 0
## Nur Gegner: Entern-Einstellungen {party, waves, self_destruct} (leer = entert nicht) und die
## Leute, die im Teleporterraum auf ihr Enterkommando warten.
var boarding: Dictionary = {}
var boarders: Array[CrewMember] = []
## Enterer -> Sekunden Sabotage im aktuellen Raum.
var _sabotage := {}
## Zähler aller Sabotage-Stufen durch Enterer an Bord (Boarding misst daran den Erfolg eines Kommandos).
var intruder_sabotage := 0
## Faktor auf SABOTAGE_TIME (Schwierigkeit: auf Leicht brauchen Enterer länger je Stufe).
var sabotage_time_factor := 1.0
## Todesursachen der eigenen Crew seit dem letzten Abholen (Name -> Ursache), fürs Run-Protokoll:
## "entern" (Nahkampf mit Enterern), "treffer", "feuer", "sauerstoff", "drueben" (Außenteam auf dem
## Gegnerschiff), sonst "ereignis".
var death_causes := {}
## Enterer mit festem Zielraum (Befehl des Spielers an sein Außenteam): Enterer -> Raum. Sie gehen
## dorthin, kämpfen und sabotieren dort und ziehen nicht weiter.
var _hold := {}
## Crew verlässt Räume mit zu wenig Luft von selbst (siehe oben). Gegner aus: Ihre KI stellt die
## Leute selbst auf.
var auto_retreat := true
## Crew, die gerade erstickt (für das einmalige Ereignis `suffocating`) -> true.
var _suffocating := {}
## Crew ohne Ausweichraum -> Sekunden bis zur nächsten Suche.
var _retreat_wait := {}
## Meldungen für die Darstellung (z. B. Reparatur fertig); wer sie liest, leert die Liste.
var events: Array[Dictionary] = []


func _init(p_layout: ShipLayout) -> void:
	layout = p_layout
	var st := layout.stats
	max_hull = int(st.get("hull", 0))
	hull = max_hull
	shield_recharge = float(st.get("shield_recharge", SHIELD_RECHARGE))
	if st.has("reactor"):
		systems["reaktor"] = ShipSystem.new("reaktor", int(st["reactor"]))
	var caps: Dictionary = st.get("systems", {})
	for id: String in caps:
		systems[id] = ShipSystem.new(id, int(caps[id]))
	var power: Dictionary = st.get("power", {})
	for id: String in power:
		if systems.has(id):
			systems[id].wanted = int(power[id])
	for weapon_id: String in st.get("weapons", []):
		weapons.append(Weapon.create(weapon_id))
	for i in mini(int(st.get("weapons_powered", 0)), weapons.size()):
		weapons[i].wanted = true
	_rebalance()
	shield_layers = max_shield_layers()
	for i in layout.rooms.size():
		oxygen.append(1.0)
	for i in layout.airlocks.size():
		airlock_open.append(false)
	rng.seed = 1


func get_system(id: String) -> ShipSystem:
	return systems.get(id)


## Wirksame Stufe eines Systems (0, wenn es fehlt).
func level(id: String) -> int:
	var sys: ShipSystem = systems.get(id)
	return sys.level() if sys else 0


## Verfügbare Energie: Reaktor plus Batterie (beide verlieren Balken, wenn sie getroffen werden).
func reactor_output() -> int:
	return level("reaktor") + level("batterie")


## Batterie in den ersten freien Erweiterungsraum einbauen (oder in `room_id`). Falsch, wenn schon
## eine an Bord ist oder kein Erweiterungsraum frei ist.
func install_battery(bars := 2, room_id := "") -> bool:
	return install_module("batterie", bars, room_id)


## Modul (Batterie, Teleporter, Droiden-Bay) in den ersten freien Erweiterungsraum einbauen (oder in
## `room_id`). Falsch, wenn es schon an Bord ist oder kein Erweiterungsraum frei ist.
func install_module(system: String, bars: int, room_id := "") -> bool:
	if systems.has(system) or not MODULES.has(system):
		return false
	var room := layout.room_index_by_id(room_id) if room_id != "" else -1
	if room < 0:
		room = free_expansion_room()
	if room < 0 or layout.rooms[room].system != "":
		return false
	layout.rooms[room].system = system
	layout.rooms[room].name = MODULES[system]
	systems[system] = ShipSystem.new(system, bars)
	if system == "droiden":
		bot_stock = maxi(bot_stock, 2)
	_rebalance()
	return true


## Erster freier Erweiterungsraum oder -1.
func free_expansion_room() -> int:
	for i in layout.rooms.size():
		if layout.rooms[i].system == "" and str(layout.rooms[i].id).begins_with("erweiterung"):
			return i
	return -1


## Raum eines Moduls als ID ("" = nicht eingebaut).
func module_room_id(system: String) -> String:
	var room := layout.room_of_system(system)
	return str(layout.rooms[room].id) if room >= 0 else ""


## Raum der Batterie ("" = keine).
func battery_room_id() -> String:
	return module_room_id("batterie")


func power_used() -> int:
	var used := 0
	for sys: ShipSystem in systems.values():
		if not sys.is_passive():
			used += sys.power
	return used


func power_free() -> int:
	return reactor_output() - power_used()


## Einen Balken Energie mehr. Bei Waffen wird die nächste passende Waffe eingeschaltet.
func add_power(id: String) -> bool:
	var sys: ShipSystem = systems.get(id)
	if not sys or sys.is_passive():
		return false
	if id == "waffen":
		for i in weapons.size():
			if not weapons[i].powered and set_weapon_wanted(i, true):
				return true
		return false
	if sys.power >= sys.usable() or power_free() < 1:
		return false
	sys.wanted = sys.power + 1
	_rebalance()
	return true


## Einen Balken Energie weniger. Bei Waffen wird die letzte eingeschaltete Waffe abgeschaltet.
func remove_power(id: String) -> bool:
	var sys: ShipSystem = systems.get(id)
	if not sys or sys.is_passive():
		return false
	if id == "waffen":
		for i in range(weapons.size() - 1, -1, -1):
			if weapons[i].powered:
				return set_weapon_wanted(i, false)
		return false
	if sys.power <= 0:
		return false
	sys.wanted = sys.power - 1
	_rebalance()
	return true


## Waffe ein- oder ausschalten. Falsch, wenn Energie oder heile Waffenbalken fehlen.
func set_weapon_wanted(idx: int, on: bool) -> bool:
	var sys: ShipSystem = systems.get("waffen")
	if not sys or idx < 0 or idx >= weapons.size():
		return false
	var weapon := weapons[idx]
	if on and not weapon.powered:
		if power_free() < weapon.cost or sys.power + weapon.cost > sys.usable():
			return false
	weapon.wanted = on
	_rebalance()
	return weapon.powered == on


func max_shield_layers() -> int:
	return level("schilde") / 2


## Wahrscheinlichkeit, einem Schuss auszuweichen. Ohne Person im Cockpit: 0.
func evasion() -> float:
	var pilot := operator_of_system("cockpit")
	if pilot == null or level("cockpit") <= 0 or level("antrieb") <= 0:
		return 0.0
	var value := level("antrieb") * EVASION_PER_ENGINE_BAR + pilot.level("cockpit") * 0.01
	var engineer := operator_of_system("antrieb")
	if engineer:
		value += 0.05 + engineer.level("antrieb") * 0.01
	return minf(value + perk_value("evasion"), MAX_EVASION)


## Faktor für Lade- und Aufladezeiten: besetzte Konsole und Erfahrung beschleunigen.
func skill_factor(system: String) -> float:
	var op := operator_of_system(system)
	if op == null:
		return 1.0
	return 1.0 + (OPERATOR_BONUS + LEVEL_BONUS * op.level(system)) * op.console_factor(system) \
		+ (Species.SYSTEM_BONUS if (Species.value(op.species, "bonus", []) as Array).has(system) else 0.0)


## Ladetempo der Waffen (1 = ohne Besatzung): Konsole, Erfahrung und Perk.
func weapon_speed() -> float:
	return skill_factor("waffen") * (1.0 + perk_value("weapon_speed"))


## Sekunden bis zur nächsten Schildschicht beim jetzigen Tempo (0 = alle Schichten stehen).
func shield_seconds_left() -> float:
	if shield_layers >= max_shield_layers():
		return 0.0
	return (1.0 - shield_progress) * shield_recharge / skill_factor("schilde")


## Sekunden, bis am System der nächste Balken repariert ist (INF = niemand repariert).
func repair_seconds_left(system: String) -> float:
	var sys: ShipSystem = systems.get(system)
	var rate: float = repair_rates.get(system, 0.0)
	if sys == null or sys.damage <= 0 or rate <= 0.0:
		return INF
	return (1.0 - sys.repair_progress) * ShipSystem.REPAIR_TIME / rate


func operator_of_system(system: String) -> CrewMember:
	var room := layout.room_of_system(system)
	return operator_of(room) if room >= 0 else null


## Treffer in einem Raum: Hüllenschaden, verletzte Crew und mit den Chancen der Waffe
## Systemschaden, Feuer und Hüllenbruch. Ohne Waffe (z. B. in Tests oder Ereignissen) trifft es
## das System immer, Feuer und Lecks mit fire_chance und breach_chance des Schiffs.
## Liefert den Schaden am System.
func take_hit(room_idx: int, amount: int, weapon: Weapon = null) -> int:
	hull = maxi(hull - roundi(amount * hull_damage_factor), 0)
	var dealt := 0
	if room_idx >= 0:
		var sys: ShipSystem = systems.get(layout.rooms[room_idx].system)
		var sys_chance := weapon.system_chance if weapon else 1.0
		if sys and rng.randf() < sys_chance:
			dealt = sys.apply_damage(amount)
		for member: CrewMember in crew + intruders + bots:
			if layout.room_index_at(member.current_tile()) == room_idx:
				_hurt(member, HP_PER_HIT * amount, "treffer")
		var tiles := layout.room_tiles(room_idx)
		if rng.randf() < (weapon.fire_chance if weapon else fire_chance):
			start_fire(tiles[rng.randi() % tiles.size()])
		if rng.randf() < (weapon.breach_chance if weapon else breach_chance):
			start_breach(tiles[rng.randi() % tiles.size()])
	_rebalance()
	return dealt


## Lädt der Sprungantrieb gerade? Braucht Antrieb mit Energie und eine Person im Cockpit.
func can_charge_jump() -> bool:
	return level("antrieb") > 0 and level("cockpit") > 0 and operator_of_system("cockpit") != null


## Sprung möglich: geladen, Antrieb hat Energie, Cockpit besetzt.
func jump_ready() -> bool:
	return jump_charge >= 1.0 and can_charge_jump()


func is_destroyed() -> bool:
	return max_hull > 0 and hull <= 0


## Die ganze Besatzung ist tot (nur, wenn es überhaupt eine gab).
func is_crew_dead() -> bool:
	return had_crew and crew.is_empty() and away.is_empty()


func start_fire(tile: Vector2i) -> void:
	if layout.is_walkable(tile) and not fires.has(tile):
		fires[tile] = 0.5
		events.append({"type": "fire_started", "tile": tile, "room": layout.room_index_at(tile)})


func start_breach(tile: Vector2i) -> void:
	if layout.is_walkable(tile) and not breaches.has(tile):
		breaches[tile] = 0.0
		events.append({"type": "breach", "tile": tile, "room": layout.room_index_at(tile)})


func fires_in_room(room: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for t: Vector2i in fires:
		if layout.room_index_at(t) == room:
			result.append(t)
	return result


func breaches_in_room(room: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for t: Vector2i in breaches:
		if layout.room_index_at(t) == room:
			result.append(t)
	return result


func is_door_open(a: Vector2i, b: Vector2i) -> bool:
	return door_open.get(ShipLayout.door_key(a, b), false)


func set_door_open(a: Vector2i, b: Vector2i, open: bool) -> void:
	if layout.has_door(a, b):
		door_open[ShipLayout.door_key(a, b)] = open


func toggle_door(a: Vector2i, b: Vector2i) -> bool:
	set_door_open(a, b, not is_door_open(a, b))
	return is_door_open(a, b)


## Alle Türen auf oder zu.
func set_all_doors(open: bool) -> void:
	for pair: Array in layout.door_list():
		set_door_open(pair[0], pair[1], open)


func any_door_open() -> bool:
	return door_open.values().has(true)


func any_airlock_open() -> bool:
	return airlock_open.has(true)


func close_airlocks() -> void:
	for i in airlock_open.size():
		airlock_open[i] = false


func toggle_airlock(idx: int) -> bool:
	if idx < 0 or idx >= airlock_open.size():
		return false
	airlock_open[idx] = not airlock_open[idx]
	return airlock_open[idx]


func average_oxygen() -> float:
	if oxygen.is_empty():
		return 1.0
	var total := 0.0
	for o in oxygen:
		total += o
	return total / oxygen.size()


## Alle Personen im Raum löschen, flicken oder reparieren – in dieser Reihenfolge.
func _crew_work(delta: float) -> void:
	var idle := {}  # Raum -> [stehende Personen und Bots]
	for member in crew + bots:
		member.activity = "kaempfen" if _fighting.has(member) else ""
		if not member.is_moving() and not _fighting.has(member):
			var room := layout.room_index_at(member.tile)
			if room >= 0:
				if not idle.has(room):
					idle[room] = []
				idle[room].append(member)
	var busy := {}
	for room: int in idle:
		var workers: Array = idle[room]
		var room_fires := fires_in_room(room)
		if not room_fires.is_empty():
			busy[room] = true
			for i in workers.size():
				var t: Vector2i = room_fires[i % room_fires.size()]
				workers[i].set_activity("loeschen", t)
				if fires.has(t):
					fires[t] -= delta * EXTINGUISH * _work_factor(workers[i]) * repair_speed
					if fires[t] <= 0.0:
						fires.erase(t)
						events.append({"type": "extinguished", "tile": t, "room": room})
			continue
		var room_breaches := breaches_in_room(room)
		if not room_breaches.is_empty():
			busy[room] = true
			var t: Vector2i = room_breaches[0]
			var power := 0.0
			for member: CrewMember in workers:
				member.set_activity("flicken", t)
				power += _work_factor(member)
			breaches[t] += delta * power * repair_speed / BREACH_REPAIR_TIME
			if breaches[t] >= 1.0:
				breaches.erase(t)
				events.append({"type": "breach_fixed", "tile": t, "room": room})
	for sys: ShipSystem in systems.values():
		var room := layout.room_of_system(sys.id)
		var workers := 0.0
		if sys.damage > 0 and room >= 0 and not busy.has(room) and idle.has(room):
			for member: CrewMember in idle[room]:
				workers += _work_factor(member)
				var console: Variant = layout.console_of(room)
				member.set_activity("reparieren", console if console != null and console != member.tile else layout.rooms[room].pos)
		if workers <= 0.0 and sys.damage > 0:
			workers = perk_value("drone_repair")  # Reparaturdrohne arbeitet, wo niemand steht
		repair_rates[sys.id] = workers * repair_speed if sys.damage > 0 else 0.0
		if sys.repair(delta, workers * repair_speed):
			events.append({"type": "repaired", "system": sys.id, "room": room})


## Arbeitstempo beim Löschen, Flicken, Reparieren: Crew nach Spezies und Erfahrung, Bots fest.
func _work_factor(member: CrewMember) -> float:
	return BOT_REPAIR if bots.has(member) else member.repair_factor()


## Gibt es in diesem Raum etwas zu tun (Feuer, Leck, beschädigtes System)?
func room_needs_work(room: int) -> bool:
	if not fires_in_room(room).is_empty() or not breaches_in_room(room).is_empty():
		return true
	var sys: ShipSystem = systems.get(layout.rooms[room].system)
	return sys != null and sys.damage > 0


## Nachfüllen je Sekunde und Raum durch die Lebenserhaltung (ohne den Verbrauch O2_DRAIN).
func oxygen_refill() -> float:
	var lvl := level("lebenserhaltung")
	if lvl < O2_REFILL_BY_LEVEL.size():
		return O2_REFILL_BY_LEVEL[lvl]
	return float(O2_REFILL_BY_LEVEL.back()) + (lvl - O2_REFILL_BY_LEVEL.size() + 1) * 0.05


func _update_oxygen(delta: float) -> void:
	# Ohne eigenes System (Gegnerschiffe) hängt die Lebenserhaltung am Reaktor: Ist er ganz zerstört,
	# kommt keine Luft mehr nach.
	var refill := float(layout.stats.get("oxygen_regen", 0.0)) if level("reaktor") > 0 or not systems.has("reaktor") else 0.0
	if systems.has("lebenserhaltung"):
		refill = oxygen_refill()
	for r in oxygen.size():
		oxygen[r] += (refill - O2_DRAIN) * delta
	for t: Vector2i in fires:
		oxygen[layout.room_index_at(t)] -= O2_FIRE_USE * delta
	for t: Vector2i in breaches:
		oxygen[layout.room_index_at(t)] -= O2_BREACH_LEAK * delta
	for i in airlock_open.size():
		if airlock_open[i]:
			oxygen[layout.room_index_at(layout.airlocks[i].tile)] -= O2_VENT * delta
	var share := minf(delta * O2_FLOW, 0.5)
	for pair: Array in layout.door_list():
		if not is_door_open(pair[0], pair[1]):
			continue
		var ra := layout.room_index_at(pair[0])
		var rb := layout.room_index_at(pair[1])
		var flow := (oxygen[ra] - oxygen[rb]) * share * 0.5
		oxygen[ra] -= flow
		oxygen[rb] += flow
	for r in oxygen.size():
		oxygen[r] = clampf(oxygen[r], 0.0, 1.0)


func _update_fires(delta: float) -> void:
	var spread: Array[Vector2i] = []
	for t: Vector2i in fires.keys():
		var room := layout.room_index_at(t)
		var o := oxygen[room]
		if o < FIRE_DIE_O2:
			fires[t] -= delta * FIRE_BURNOUT
			if fires[t] <= 0.0:
				fires.erase(t)
				events.append({"type": "extinguished", "tile": t, "room": room})
			continue
		fires[t] = minf(fires[t] + delta * FIRE_GROWTH * fire_factor(), 1.0)
		if o > FIRE_MIN_O2 and rng.randf() < FIRE_SPREAD * fire_factor() * delta:
			var options: Array[Vector2i] = []
			for n in layout.neighbors(t):
				if fires.has(n) or (layout.room_index_at(n) != room and not is_door_open(t, n)):
					continue
				options.append(n)
			if not options.is_empty():
				spread.append(options[rng.randi() % options.size()])
	for t in spread:
		start_fire(t)
	var per_room := {}
	for t: Vector2i in fires:
		var room := layout.room_index_at(t)
		per_room[room] = per_room.get(room, 0) + 1
	for room: int in per_room:
		var sys: ShipSystem = systems.get(layout.rooms[room].system)
		if not sys or sys.usable() <= 0:
			continue
		_fire_damage[sys.id] = _fire_damage.get(sys.id, 0.0) + delta * FIRE_SYSTEM_DAMAGE * per_room[room]
		if _fire_damage[sys.id] >= 1.0:
			_fire_damage[sys.id] = 0.0
			sys.apply_damage(1)


func _update_crew_health(delta: float) -> void:
	var medbay := layout.room_of_system("medbay")
	for member: CrewMember in crew + intruders:
		var t := member.current_tile()
		var room := layout.room_index_at(t)
		var damage := 0.0
		var cause := "feuer"
		if fires.has(t):
			damage += HP_FIRE_TILE * member.fire_factor()
		elif room >= 0 and not fires_in_room(room).is_empty():
			damage += HP_FIRE_ROOM * member.fire_factor()
		var choking := room >= 0 and oxygen[room] < O2_LOW and member.breathes()
		if choking:
			if damage <= 0.0:
				cause = "sauerstoff"
			damage += HP_SUFFOCATE
		if crew.has(member):
			_note_suffocating(member, choking, room)
		var heal := member.medbay_factor()
		if room == medbay and room >= 0 and not member.is_moving() and level("medbay") > 0 and heal > 0.0 and crew.has(member):
			if member.hp < member.max_hp and member.activity == "":
				member.activity = "heilen"
			member.hp = minf(member.hp + level("medbay") * HEAL_PER_LEVEL * heal * delta, member.max_hp)
		var regen := float(Species.value(member.species, "regen", 0.0))
		if regen > 0.0 and damage <= 0.0 and member.hp < member.max_hp:
			member.hp = minf(member.hp + regen * delta, member.max_hp)  # Petrani wachsen nach
		if damage > 0.0:
			_hurt(member, damage * delta, cause)


## Meldet einmal `suffocating`, wenn eine Person zu ersticken beginnt und nicht gerade hinausgeht.
func _note_suffocating(member: CrewMember, choking: bool, room: int) -> void:
	if not choking:
		_suffocating.erase(member)
		return
	if _suffocating.has(member) or is_retreating(member):
		return
	_suffocating[member] = true
	events.append({"type": "suffocating", "name": member.display_name, "room": room,
		"tile": member.tile_position(), "member": member})


## Erstickt diese Person gerade (unter O2_LOW, atmet)?
func is_suffocating(member: CrewMember) -> bool:
	var room := layout.room_index_at(member.tile)
	return room >= 0 and oxygen[room] < O2_LOW and member.breathes()


## Geht die Person gerade wegen schlechter Luft hinaus?
func is_retreating(member: CrewMember) -> bool:
	return member.is_moving() and member.retreat_tile != Vector2i(-1, -1)


## Luft im schlechtesten Raum, in dem eigene (atmende) Crew steht; ohne solche Crew der Schnitt.
## Für die Anzeige oben links: Ein leerer Raum mit Crew darin fällt im Schnitt kaum auf.
func crew_air() -> float:
	var worst := INF
	for member in crew:
		var room := layout.room_index_at(member.tile)
		if room >= 0 and member.breathes():
			worst = minf(worst, oxygen[room])
	return average_oxygen() if worst == INF else worst


## Rückzug aus schlechter Luft und Rückkehr an den alten Platz (nur auto_retreat).
func _air_retreat(delta: float) -> void:
	for member in crew:
		if member.is_moving() or _fighting.has(member) or not member.breathes():
			continue
		var room := layout.room_index_at(member.tile)
		if room < 0:
			continue
		if member.air_order_room >= 0 and (room != member.air_order_room or oxygen[room] >= O2_RETURN):
			member.air_order_room = -1  # Befehl erfüllt: Raum verlassen oder Luft wieder gut
		if oxygen[room] < O2_RETREAT:
			if member.air_order_room == room:
				continue
			if not breaches_in_room(room).is_empty() and member.hp > member.max_hp * PATCH_UNTIL_HP:
				continue  # flickt das Leck zu Ende, statt den Raum aufzugeben
			_retreat_wait[member] = float(_retreat_wait.get(member, 0.0)) - delta
			if _retreat_wait[member] > 0.0:
				continue
			var refuge: Variant = _air_refuge(member, room)
			if refuge == null:
				_retreat_wait[member] = RETREAT_RETRY
				continue
			_retreat_wait.erase(member)
			if member.retreat_tile == Vector2i(-1, -1):
				member.retreat_tile = member.tile
			member.pinned = false
			_walk_to(member, refuge)
			events.append({"type": "crew_retreat", "name": member.display_name, "room": room,
				"tile": member.tile_position(), "member": member})
			continue
		_retreat_wait.erase(member)
		var back := member.retreat_tile
		if back == Vector2i(-1, -1) or room == layout.room_index_at(back):
			member.retreat_tile = Vector2i(-1, -1)
			continue
		var home := layout.room_index_at(back)
		if oxygen[home] < O2_RETURN or not fires_in_room(home).is_empty():
			continue
		member.retreat_tile = Vector2i(-1, -1)
		if _reserved_tiles(member).has(back):
			order_move(member, home)
		elif _walk_to(member, back):
			member.pinned = layout.is_console(back)


## Freie Kachel im nächsten Raum mit mindestens O2_SAFE Luft und ohne Feuer (kürzester Weg),
## sonst null.
func _air_refuge(member: CrewMember, from_room: int) -> Variant:
	var start := member.tile
	var reserved := _reserved_tiles(member)
	var best: Variant = null
	var best_len := 0
	for r in layout.rooms.size():
		if r == from_room or oxygen[r] < O2_SAFE or not fires_in_room(r).is_empty():
			continue
		for t in layout.room_tiles(r):
			if reserved.has(t) or not layout.is_walkable(t):
				continue
			var length := layout.find_path(start, t).size()
			if length == 0:
				continue
			if best == null or length < best_len:
				best = t
				best_len = length
	return best


## Verletzt ein Crewmitglied (z. B. bei einem Außeneinsatz); bei 0 LP stirbt es.
func hurt(member: CrewMember, amount: float, cause := "ereignis") -> void:
	_hurt(member, amount, cause)


## Neue Crew auf die erste freie Kachel, bevorzugt in Räumen ohne System (Erweiterungen).
## Falsch, wenn das Schiff voll ist.
func add_crew_anywhere(p_name: String, species: String) -> CrewMember:
	var reserved := _reserved_tiles(null)
	for prefer_empty in [true, false]:
		for room in layout.rooms.size():
			if prefer_empty and layout.rooms[room].system != "":
				continue
			for t in layout.room_tiles(room):
				if layout.is_walkable(t) and not reserved.has(t):
					return add_crew(p_name, species, t)
	return null


func _hurt(member: CrewMember, amount: float, cause := "ereignis") -> void:
	member.hp -= amount
	if member.hp > 0.0:
		return
	member.hp = 0.0
	_fighting.erase(member)
	if crew.has(member):
		crew.erase(member)
		_suffocating.erase(member)
		_retreat_wait.erase(member)
		death_causes[member.display_name] = cause
		events.append({"type": "crew_died", "name": member.display_name, "tile": member.tile_position(), "member": member})
	elif intruders.has(member):
		intruders.erase(member)
		_sabotage.erase(member)
		_hold.erase(member)
		events.append({"type": "intruder_died", "name": member.display_name, "tile": member.tile_position(), "member": member})
	elif bots.has(member):
		bots.erase(member)
		bot_stock = maxi(bot_stock - 1, 0)
		events.append({"type": "bot_destroyed", "name": member.display_name, "tile": member.tile_position(), "member": member})


# --- Enterer und Nahkampf ---


## Setzt einen Enterer (feindliche Crew) auf eine Kachel dieses Schiffs.
func add_intruder(p_name: String, species: String, tile: Vector2i) -> CrewMember:
	assert(layout.is_walkable(tile), "Enterer-Kachel %s liegt in keinem Raum" % tile)
	var member := CrewMember.new(p_name, species, tile)
	intruders.append(member)
	return member


## Schickt einen Enterer in einen Raum (erste Kachel, die kein anderer Enterer ansteuert).
## Geschlossene Türen auf dem Weg bricht er unterwegs auf.
func move_intruder(member: CrewMember, room_idx: int) -> bool:
	if room_idx < 0 or room_idx >= layout.rooms.size():
		return false
	var taken := {}
	for other in intruders:
		if other != member:
			taken[other.destination()] = true
	var start := _start_tile(member)
	for t in layout.room_tiles(room_idx):
		if taken.has(t) or not layout.is_walkable(t):
			continue
		var path := layout.find_path(start, t)
		if t != start and path.is_empty():
			continue
		if member.is_moving():
			path.push_front(start)
		member.path = path
		return true
	return false


func is_fighting(member: CrewMember) -> bool:
	return _fighting.has(member)


## Türstufe: Stufe des Systems „tueren“, ohne dieses System 1.
func door_level() -> int:
	return maxi(level("tueren"), 1) if systems.has("tueren") else 1


func door_break_time() -> float:
	return DOOR_BREAK_TIME * door_level()


## Enterer laufen; vor einer geschlossenen Tür bleiben sie stehen und brechen sie auf.
func _move_intruders(delta: float) -> void:
	var working := {}
	for member in intruders:
		if _fighting.has(member):
			member.activity = "kaempfen"
			continue
		member.activity = ""
		if member.is_moving() and member.step_progress == 0.0:
			var next: Vector2i = member.path[0]
			if layout.has_door(member.tile, next) and not is_door_open(member.tile, next):
				var key: Variant = ShipLayout.door_key(member.tile, next)
				member.set_activity("aufbrechen", next)
				working[key] = true
				_door_break[key] = _door_break.get(key, 0.0) + delta
				if _door_break[key] >= door_break_time():
					_door_break.erase(key)
					set_door_open(member.tile, next, true)
					events.append({"type": "door_broken", "tile": next, "room": layout.room_index_at(next)})
				continue
		member.update(delta)
	for key: Variant in _door_break.keys():
		if not working.has(key):
			_door_break.erase(key)  # niemand mehr an der Tür: von vorn


## Nahkampf: Crew und Enterer im selben Raum greifen sich an. Wer steht, schlägt zu (auf den
## Gegner mit den wenigsten LP im Raum); getroffen werden kann jeder im Raum, auch wer läuft.
## Der Schaden wird gleichzeitig verrechnet.
func _fight(delta: float) -> void:
	_fighting.clear()
	if intruders.is_empty():
		return
	var hits: Array = []  # [Ziel, Schaden]
	var defenders: Array = crew + bots
	for sides: Array in [[defenders, intruders], [intruders, defenders]]:
		for attacker: CrewMember in sides[0]:
			var room := layout.room_index_at(attacker.current_tile())
			if room < 0:
				continue
			var target: CrewMember = null
			for enemy: CrewMember in sides[1]:
				if layout.room_index_at(enemy.current_tile()) != room:
					continue
				if target == null or enemy.hp < target.hp:
					target = enemy
			if target == null:
				continue
			if attacker.is_moving():
				continue
			_fighting[attacker] = true
			attacker.set_activity("kaempfen", target.current_tile())
			var dps := CrewMember.MELEE_DPS_PER_POINT * BOT_MELEE if bots.has(attacker) else attacker.melee_dps()
			hits.append([target, dps * delta])
	for hit: Array in hits:
		_hurt(hit[0], hit[1], "entern")


func _rebalance() -> void:
	var remaining := reactor_output()
	var order: Array = POWER_PRIORITY.duplicate()
	for id: String in systems:
		if not order.has(id):
			order.append(id)
	for id: String in order:
		var sys: ShipSystem = systems.get(id)
		if not sys or sys.is_passive():
			continue
		var budget := mini(sys.usable(), remaining)
		if id == "waffen":
			var used := 0
			var wanted := 0
			for weapon in weapons:
				weapon.powered = weapon.wanted and used + weapon.cost <= budget
				if weapon.powered:
					used += weapon.cost
				if weapon.wanted:
					wanted += weapon.cost
			sys.power = used
			sys.wanted = wanted
		else:
			sys.power = clampi(sys.wanted, 0, budget)
		remaining -= sys.power
	shield_layers = mini(shield_layers, max_shield_layers())


func _update_combat(delta: float) -> void:
	_fight(delta)
	_crew_work(delta)
	_update_oxygen(delta)
	_update_fires(delta)
	_update_crew_health(delta)
	_rebalance()
	if shield_layers < max_shield_layers():
		shield_progress += delta * skill_factor("schilde") / shield_recharge
		if shield_progress >= 1.0:
			shield_progress = 0.0
			shield_layers += 1
	else:
		shield_progress = 0.0
	if not in_combat:
		if can_charge_jump():
			jump_charge = minf(jump_charge + delta * (1 + level("antrieb")) * skill_factor("antrieb") / PEACE_JUMP_TIME, 1.0)
	elif can_charge_jump():
		jump_charge = minf(jump_charge + delta * level("antrieb") * skill_factor("antrieb") / JUMP_TIME, 1.0)
	var speed := weapon_speed()
	for weapon in weapons:
		var was_powered := weapon.powered
		if not in_combat:
			weapon.powered = false  # außerhalb des Kampfs laden Waffen nicht
		weapon.update(delta, speed)
		weapon.powered = was_powered


# --- Ausbau: Perks und Waffenplätze ---


func has_perk(id: String) -> bool:
	return perks.has(id)


## Summe eines Perk-Werts über alle gekauften Perks (0, wenn keiner ihn hat).
func perk_value(key: String) -> float:
	var total := 0.0
	for id in perks:
		total += float(Upgrades.perk(id).get(key, 0.0))
	return total


## Faktor für Wachstum und Ausbreitung von Feuer (Brandschutzanlage).
func fire_factor() -> float:
	var factor := 1.0
	for id in perks:
		factor *= float(Upgrades.perk(id).get("fire_factor", 1.0))
	return factor


## Waffenplätze am Schiff (data/ships: weapon_slots); ohne Angabe so viele, wie eingebaut sind.
func weapon_slots() -> int:
	return int(layout.stats.get("weapon_slots", maxi(weapons.size(), 1)))


## Neue Waffe: in einen freien Platz, sonst ins Lager. Falsch, wenn beides voll ist.
func add_weapon(weapon_id: String) -> bool:
	if weapons.size() < weapon_slots():
		weapons.append(Weapon.create(weapon_id))
		_rebalance()
		return true
	if stored_weapons.size() < Upgrades.weapon_storage():
		stored_weapons.append(weapon_id)
		return true
	return false


## Eingebaute Waffe ins Lager. Falsch, wenn das Lager voll ist oder es die letzte eingebaute Waffe
## wäre (ohne Waffe bliebe im nächsten Kampf nur die Flucht).
func store_weapon(idx: int) -> bool:
	if idx < 0 or idx >= weapons.size() or weapons.size() <= 1 or stored_weapons.size() >= Upgrades.weapon_storage():
		return false
	stored_weapons.append(weapons[idx].id)
	weapons.remove_at(idx)
	_rebalance()
	return true


## Waffe aus dem Lager einbauen (ausgeschaltet). Falsch, wenn kein Platz frei ist.
func install_weapon(store_idx: int) -> bool:
	if store_idx < 0 or store_idx >= stored_weapons.size() or weapons.size() >= weapon_slots():
		return false
	weapons.append(Weapon.create(stored_weapons[store_idx]))
	stored_weapons.remove_at(store_idx)
	_rebalance()
	return true


## Alle Waffen an Bord (eingebaut, dann Lager) als IDs, z. B. für den Verkauf.
func all_weapon_ids() -> Array[String]:
	var out: Array[String] = []
	for w in weapons:
		out.append(w.id)
	out.append_array(stored_weapons)
	return out


## Entfernt eine Waffe nach Index in all_weapon_ids (Verkauf).
func remove_weapon_at(idx: int) -> String:
	if idx < 0:
		return ""
	if idx < weapons.size():
		var id := weapons[idx].id
		weapons.remove_at(idx)
		_rebalance()
		return id
	idx -= weapons.size()
	if idx < stored_weapons.size():
		var id := stored_weapons[idx]
		stored_weapons.remove_at(idx)
		return id
	return ""


## Kampfende bzw. Sprung: nur was zum Kampf selbst gehört, wird zurückgesetzt. Waffen sind
## ungeladen und ohne Ziel, laufende Crew steht auf ihrem Ziel. Der Sprungantrieb behält seine
## Ladung (geleert wird er beim Sprung selbst, siehe RunState.jump_to).
## Nichts wird automatisch repariert oder aufgeladen: Hülle, Systemschäden, Lecks, Feuer, Luft,
## Schilde, Türen, Schleusen und verletzte Crew bleiben, bis die Crew sie behebt (im Kampf oder
## in der Zeit danach) oder eine Reparaturstation hilft.
func end_combat() -> void:
	in_combat = false
	hull_damage_factor = 1.0
	for weapon in weapons:
		weapon.charge = 0.0
		weapon.target = -1
	for member in crew:
		if member.is_moving():
			member.tile = member.destination()
			member.path.clear()
		member.step_progress = 0.0
		member.activity = ""
	bots.clear()  # Abwehrbots warten in der Droiden-Bay
	intruders.clear()
	_sabotage.clear()
	_hold.clear()
	_door_break.clear()
	_fighting.clear()
	events.clear()
	_rebalance()


## Reparaturstation: alle Systeme heil, Lecks geflickt, Feuer gelöscht, Luft aufgefüllt.
func repair_systems() -> void:
	fires.clear()
	breaches.clear()
	_fire_damage.clear()
	for sys: ShipSystem in systems.values():
		sys.damage = 0
		sys.repair_progress = 0.0
	for r in oxygen.size():
		oxygen[r] = 1.0
	_rebalance()


## Beschädigte Systembalken insgesamt.
func system_damage() -> int:
	var total := 0
	for sys: ShipSystem in systems.values():
		total += sys.damage
	return total


func add_crew(p_name: String, species: String, tile: Vector2i, experience := {}) -> CrewMember:
	assert(layout.is_walkable(tile), "Crew-Startkachel %s liegt in keinem Raum" % tile)
	var member := CrewMember.new(p_name, species, tile)
	member.experience = experience.duplicate()
	crew.append(member)
	had_crew = true
	return member


func update(delta: float) -> void:
	for member in crew:
		member.update(delta)
	_move_intruders(delta)
	_intruder_ai(delta)
	_update_bots(delta)
	_staff_consoles()
	if auto_retreat:
		_air_retreat(delta)
	for member in crew:
		if not member.is_moving() and layout.is_console(member.tile):
			var room := layout.room_index_at(member.tile)
			member.gain_experience(layout.rooms[room].system, delta * XP_PER_SECOND)
	_update_combat(delta)
	for member in crew:
		if member.activity in ["loeschen", "flicken", "reparieren"]:
			member.gain_experience(CrewMember.REPAIR_SKILL, delta * REPAIR_XP_PER_SECOND)


## Crewmitglied, das gerade (überwiegend) auf dieser Kachel steht.
func crew_at_tile(tile: Vector2i) -> CrewMember:
	for member in crew:
		if Vector2i(member.tile_position().round()) == tile:
			return member
	return null


## Nächstes Crewmitglied innerhalb von `radius` Kacheln um eine Position (in Kacheln,
## Kachelmitte = ganze Zahl). Großzügiger als crew_at_tile, damit knappe Treffer zählen.
func crew_near(pos: Vector2, radius: float) -> CrewMember:
	var best: CrewMember = null
	var best_dist := radius
	for member in crew:
		var dist := member.tile_position().distance_to(pos)
		if dist <= best_dist:
			best = member
			best_dist = dist
	return best


## Crewmitglied, das gerade auf einer Konsole sitzt (nicht nur unterwegs dorthin).
func operator_of(room_idx: int) -> CrewMember:
	var console: Variant = layout.console_of(room_idx)
	if console == null:
		return null
	for member in crew:
		if not member.is_moving() and member.tile == console and not _fighting.has(member):
			return member
	return null


## Schickt ein Crewmitglied auf eine bestimmte Kachel. Steht dort schon jemand
## (oder ist unterwegs dorthin), weicht diese Person auf die nächste freie Kachel aus,
## sofern `displace` gesetzt ist; sonst wird der Befehl abgelehnt.
func order_move_to_tile(member: CrewMember, tile: Vector2i, displace := true) -> bool:
	if not layout.is_walkable(tile):
		return false
	var occupant: CrewMember = null
	for other in crew:
		if other != member and other.destination() == tile:
			occupant = other
	if occupant and not displace:
		return false
	if not _walk_to(member, tile):
		return false
	member.pinned = layout.is_console(tile)
	_note_order(member, layout.room_index_at(tile))
	if occupant:
		occupant.pinned = false
		var free: Variant = _nearest_free_tile(tile, layout.room_index_at(tile), occupant)
		if free != null:
			_walk_to(occupant, free)
	return true


## Schickt ein Crewmitglied in einen Raum, auf die nächstgelegene freie Kachel.
## Falsch, wenn der Raum voll oder unerreichbar ist.
func order_move(member: CrewMember, room_idx: int) -> bool:
	if room_idx < 0 or room_idx >= layout.rooms.size():
		return false
	var start := _start_tile(member)
	var reserved := _reserved_tiles(member)
	var best: Variant = null
	var best_len := 0
	for t in layout.room_tiles(room_idx):
		if reserved.has(t):
			continue
		var length := layout.find_path(start, t).size()
		if t != start and length == 0:
			continue
		if best == null or length < best_len:
			best = t
			best_len = length
	if best == null:
		return false
	member.pinned = false
	if not _walk_to(member, best):
		return false
	_note_order(member, room_idx)
	return true


## Eigener Befehl: Der gemerkte Platz (Rückzug) verfällt. Ist im Zielraum wenig Luft, bleibt die
## Person dort trotzdem (Leck flicken, Enterer stellen).
func _note_order(member: CrewMember, room_idx: int) -> void:
	member.retreat_tile = Vector2i(-1, -1)
	_retreat_wait.erase(member)
	var bad := room_idx >= 0 and oxygen[room_idx] < O2_RETURN
	member.air_order_room = room_idx if bad else -1


func _staff_consoles() -> void:
	for room in layout.rooms.size():
		var console: Variant = layout.console_of(room)
		if console == null:
			continue
		var system: String = layout.rooms[room].system
		var seated: CrewMember = null
		for member in crew:
			if member.destination() == console:
				seated = member
		if seated and seated.is_moving():
			continue  # jemand ist schon auf dem Weg zur Konsole
		var best: CrewMember = null
		for member in crew:
			if member.is_moving() or layout.room_index_at(member.tile) != room or _fighting.has(member):
				continue
			if best == null or member.level(system) > best.level(system):
				best = member
		if best == null or best == seated:
			continue
		if seated == null:
			_walk_to(best, console)
		elif not seated.pinned and best.level(system) > seated.level(system):
			var free_tile := best.tile
			_walk_to(best, console)
			_walk_to(seated, free_tile)


func _start_tile(member: CrewMember) -> Vector2i:
	return member.path[0] if member.is_moving() else member.tile


## Ziele aller anderen Crewmitglieder.
func _reserved_tiles(except: CrewMember) -> Dictionary:
	var reserved := {}
	for other in crew:
		if other != except:
			reserved[other.destination()] = true
	return reserved


## Nächste freie Kachel ab `from`, bevorzugt im Raum `room_idx`, sonst irgendwo im Schiff.
func _nearest_free_tile(from: Vector2i, room_idx: int, member: CrewMember) -> Variant:
	var reserved := _reserved_tiles(member)
	var fallback: Variant = null
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_front()
		if not reserved.has(t):
			if layout.room_index_at(t) == room_idx:
				return t
			if fallback == null:
				fallback = t
		for n in layout.neighbors(t):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return fallback


## Setzt den Weg zur Zielkachel. Ein angefangener Schritt wird zu Ende gelaufen.
func _walk_to(member: CrewMember, target: Vector2i) -> bool:
	var start := _start_tile(member)
	var path := layout.find_path(start, target)
	if target != start and path.is_empty():
		return false
	if member.is_moving():
		path.push_front(start)
	else:
		member.step_progress = 0.0
	member.path = path
	return true


# --- Entern: Sabotage, Teleporter, Abwehrbots ---


## Schickt einen Enterer in einen Raum und hält ihn dort (Befehl an das eigene Außenteam).
func hold_intruder(member: CrewMember, room_idx: int) -> bool:
	if not intruders.has(member) or room_idx < 0 or room_idx >= layout.rooms.size():
		return false
	_hold[member] = room_idx
	_sabotage.erase(member)
	if layout.room_index_at(member.destination()) == room_idx:
		return true
	return move_intruder(member, room_idx)


## Raum, in dem ein Enterer auf Befehl bleibt (-1 = keiner, er handelt selbst).
func held_room(member: CrewMember) -> int:
	return int(_hold.get(member, -1))


## Enterer ohne Gegner im Raum: System beschädigen oder zum nächsten heilen System ziehen.
## Wer einen festen Zielraum hat (`_hold`), läuft dorthin und bleibt dort.
func _intruder_ai(delta: float) -> void:
	for member in intruders:
		if _fighting.has(member) or member.is_moving() or member.activity == "aufbrechen":
			continue
		var room := layout.room_index_at(member.tile)
		if _hold.has(member) and room != _hold[member]:
			_sabotage.erase(member)
			if not move_intruder(member, _hold[member]):
				_hold.erase(member)  # Raum nicht erreichbar: wieder selbstständig
			continue
		var sys: ShipSystem = systems.get(layout.rooms[room].system) if room >= 0 else null
		if sys and sys.usable() > 0:
			member.set_activity("sabotieren", layout.rooms[room].pos)
			_sabotage[member] = float(_sabotage.get(member, 0.0)) + delta
			if _sabotage[member] >= SABOTAGE_TIME * sabotage_time_factor:
				_sabotage[member] = 0.0
				sys.apply_damage(1)
				sys.repair_progress = 0.0
				intruder_sabotage += 1
				events.append({"type": "sabotage", "system": sys.id, "room": room, "tile": member.tile})
				_rebalance()
			continue
		_sabotage.erase(member)
		if _hold.has(member):
			continue  # bleibt auf Befehl im Raum, auch wenn dort nichts mehr heil ist
		var next := next_sabotage_room(member)
		if next >= 0 and next != room:
			move_intruder(member, next)


## Nächster Raum mit heilem System für einen Enterer (kürzester Weg, bei Gleichstand nach
## SABOTAGE_PRIORITY); -1, wenn alles zerstört ist.
func next_sabotage_room(member: CrewMember) -> int:
	var start := _start_tile(member)
	var here := layout.room_index_at(start)
	var best := -1
	var best_score := INF
	for r in layout.rooms.size():
		var sys: ShipSystem = systems.get(layout.rooms[r].system)
		if sys == null or sys.usable() <= 0:
			continue
		var dist := 0
		if r != here:
			dist = layout.find_path(start, layout.rooms[r].pos).size()
			if dist == 0:
				continue  # unerreichbar
		var prio := SABOTAGE_PRIORITY.find(sys.id)
		var score := dist * 100.0 + (prio if prio >= 0 else SABOTAGE_PRIORITY.size())
		if score < best_score:
			best_score = score
			best = r
	return best


## Freie Kacheln bevorzugt im Raum `room_idx`, sonst die nächsten in der Umgebung.
func free_tiles_near(room_idx: int, count: int) -> Array[Vector2i]:
	var taken := {}
	for other: CrewMember in crew + intruders + bots:
		taken[other.destination()] = true
		taken[other.tile] = true
	var out: Array[Vector2i] = []
	for t in layout.room_tiles(room_idx):
		if out.size() < count and not taken.has(t) and layout.is_walkable(t):
			out.append(t)
			taken[t] = true
	var start: Vector2i = layout.rooms[room_idx].pos
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty() and out.size() < count:
		var t: Vector2i = queue.pop_front()
		if not taken.has(t) and layout.is_walkable(t):
			out.append(t)
			taken[t] = true
		for n in layout.neighbors(t):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return out


## Setzt eine Person (eigene Crew oder Gegner) als Enterer auf dieses Schiff in den Raum `room_idx`.
## Falsch, wenn kein Platz ist.
func receive_boarder(member: CrewMember, room_idx: int) -> bool:
	var tiles := free_tiles_near(room_idx, 1)
	if tiles.is_empty():
		return false
	_place(member, tiles[0])
	intruders.append(member)
	return true


## Holt eine eigene Person zurück an Bord (Zurückbeamen): in den Teleporterraum oder daneben.
func receive_crew(member: CrewMember) -> bool:
	var room := layout.room_of_system("teleporter")
	var tiles := free_tiles_near(room if room >= 0 else 0, 1)
	if tiles.is_empty():
		return false
	_place(member, tiles[0])
	member.home_tile = tiles[0]
	away.erase(member)
	crew.append(member)
	return true


func _place(member: CrewMember, tile: Vector2i) -> void:
	member.tile = tile
	member.path.clear()
	member.step_progress = 0.0
	member.activity = ""
	member.pinned = false


## Nimmt eine Person von Bord (sie wird weggebeamt). Eigene Crew landet in `away`.
func release(member: CrewMember) -> void:
	_fighting.erase(member)
	_sabotage.erase(member)
	_hold.erase(member)
	if crew.has(member):
		crew.erase(member)
		away.append(member)
	intruders.erase(member)


## Wer gerade im Teleporterraum steht (nicht unterwegs), in der Reihenfolge der Crew-Liste.
func crew_in_teleporter() -> Array[CrewMember]:
	var out: Array[CrewMember] = []
	var room := layout.room_of_system("teleporter")
	if room < 0:
		return out
	for member in crew:
		if not member.is_moving() and layout.room_index_at(member.tile) == room:
			out.append(member)
	return out


## Bots der Droiden-Bay: so viele wie Energie in der Bay (höchstens bot_stock). Mit Enterern an Bord
## laufen sie zu ihnen und kämpfen; sonst fliegen sie in Räume mit Arbeit (Reparaturbots, siehe
## _bot_task_room), ohne Arbeit zurück in die Bay.
func _update_bots(delta: float) -> void:
	var room := layout.room_of_system("droiden")
	var wanted := mini(level("droiden"), bot_stock) if room >= 0 else 0
	while bots.size() > wanted:
		bots.pop_back()
	while bots.size() < wanted:
		var tiles := free_tiles_near(room, 1)
		if tiles.is_empty():
			break
		var bot := CrewMember.new(Loc.t(BOT_NAME), "androide", tiles[0])
		bot.max_hp = BOT_HP
		bot.hp = BOT_HP
		bots.append(bot)
	var claimed := {}  # Raum -> true: dort arbeitet schon ein Bot
	for bot in bots:
		if not bot.is_moving() and intruders.is_empty():
			var here := layout.room_index_at(bot.tile)
			if here >= 0 and room_needs_work(here) and not claimed.has(here):
				claimed[here] = true
	for i in bots.size():
		var bot := bots[i]
		if _fighting.has(bot):
			bot.activity = "kaempfen"
		if not bot.is_moving():
			var here := layout.room_index_at(bot.tile)
			var target := room
			for enemy in intruders:
				var r := layout.room_index_at(enemy.current_tile())
				if r >= 0:
					target = r
					break
			if intruders.is_empty():
				if here >= 0 and room_needs_work(here) and claimed.has(here):
					target = here  # bleibt bei der Arbeit
				else:
					var task := _bot_task_room(bot, claimed)
					if task >= 0:
						target = task
						claimed[task] = true
			if here != target:
				var tiles := free_tiles_near(target, 1)
				if tiles.is_empty() or layout.room_index_at(tiles[0]) != target:
					tiles = layout.room_tiles(target)
					tiles = [tiles[i % tiles.size()]]
				var path := layout.find_path(bot.tile, tiles[0])
				if not path.is_empty():
					bot.path = path
		bot.update(delta)


## Reparaturbot: nächster Raum mit Arbeit, den noch kein Bot übernommen hat. Räume, in denen Crew
## steht, kommen zuletzt dran. -1 = nichts zu tun.
func _bot_task_room(bot: CrewMember, claimed: Dictionary) -> int:
	var here := layout.room_index_at(bot.tile)
	var crewed := {}
	for member in crew:
		if not member.is_moving():
			crewed[layout.room_index_at(member.tile)] = true
	var best := -1
	var best_score := INF
	for r in layout.rooms.size():
		if claimed.has(r) or not room_needs_work(r):
			continue
		var dist := 0
		if r != here:
			dist = layout.find_path(bot.tile, layout.rooms[r].pos).size()
			if dist == 0:
				continue  # unerreichbar
		var score := dist + (1000.0 if crewed.has(r) else 0.0)
		if score < best_score:
			best_score = score
			best = r
	return best
