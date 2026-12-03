class_name PlanetState
extends RefCounted
## Begehbare Planetenkarte in Draufsicht: Kachelraster wie an Bord (14 px), ein Außenteam aus
## CrewMember-Figuren, Gefahren und Fundstellen. Kein Schiff, keine Räume: Gelaufen wird über
## freie Kacheln, Felsen und Wrackwände blockieren, verriegelte Luken öffnet die Crew.
##
## Karten liegen als Zeichenraster in data/planets/*.json (fest, z. B. der Prolog) oder werden
## per Seed aus Bausteinen zusammengesetzt (data/planets/blocks.json, `generate`).
## Die Regeln für Feuer, Lecks, Luft, Heilen und Türen sind die von ShipState (gleiche Konstanten),
## damit der Prolog die Bordsteuerung lehrt: Crew neben den Brand stellen löscht, auf das Leck
## stellen flickt, an die Luke stellen bricht sie auf. Luft gibt es nur in einem abgeschlossenen
## Innenraum (`air_rect`, z. B. die Rettungskapsel); draußen ist die Atmosphäre atembar.
##
## Zeichen im Raster:
##   .  ,  Boden (Komma = Geröll, nur Optik)    #  Fels (blockiert)
##   ~     Giftgas (begehbar, Atmende verlieren Lebenspunkte); zusammenhängende Felder sind Wolken,
##         die im leichten Wind hin und her treiben (GAS_SWAY Kacheln, Felsen halten sie auf)
##   Q     Gasquelle (Boden mit Riss): Die Wolke um sie füllt sich langsam von hier aus
##   =     Wrackwand (blockiert)                 +  verriegelte Luke (blockiert, bis geöffnet)
##   *     Brand auf begehbarem Boden            S  Landeplatz mit Schiff (begehbar)
##   K     Kristalle (blockiert, nur Optik)      @  Startplatz einer Figur (Boden)
##   V     Sterbende Person (Ziel „person“)       Z  Fundstelle (Ziel „fund“, begehbar)
##   X     Leck im Boden (begehbar; Crew flickt es wie an Bord)
##   H     Medkit-Station (begehbar; wer darauf steht, heilt wie in der Medbay)
##   L     Fundstück (begehbar, wird beim Betreten aufgehoben; Kennungen aus "pickups" der
##         Karte in Lesereihenfolge, z. B. Logbuch-Einträge fürs Lexikon)

const TILE := 14
const BLOCKS_PATH := "res://data/planets/blocks.json"
const BLOCKED := ["#", "=", "K", "V"]
## Atmende Figuren im Gas verlieren so viele Lebenspunkte je Sekunde.
const GAS_DPS := 8.0
## Wind: Wolken treiben so viele Kacheln in Windrichtung und zurück, ein Hin und Her dauert
## GAS_PERIOD Sekunden. Wolken an einer Quelle treiben nicht, sie wachsen alle VENT_FILL Sekunden
## um eine Kachel (die nächste zur Quelle), bis das ganze Feld voll ist.
const GAS_SWAY := 2.0
const GAS_PERIOD := 12.0
const VENT_FILL := 1.2
## Wie an Bord: Feuer auf der Kachel, Löschen, Flicken, Ersticken, Heilen, Tür aufbrechen.
const FIRE_DPS := ShipState.HP_FIRE_TILE
const EXTINGUISH_RATE := ShipState.EXTINGUISH
const BREACH_TIME := ShipState.BREACH_REPAIR_TIME
const SUFFOCATE_DPS := ShipState.HP_SUFFOCATE
const DOOR_TIME := ShipState.DOOR_BREAK_TIME
## Heilen an der Medkit-Station: wie eine Medbay der Stufe 2.
const HEAL_DPS := ShipState.HEAL_PER_LEVEL * 2.0
## Luft im Innenraum: Lecks saugen sie ab; ohne Leck und mit offener Luke strömt Luft nach.
const AIR_LEAK := ShipState.O2_BREACH_LEAK
const AIR_INFLOW := 0.15
const AIR_LOW := 0.25
## Abstand in Kacheln, ab dem eine Figur als „bei“ einem Ziel gilt.
const NEAR := 1.5

var id := ""
var display_name := ""
var size := Vector2i.ZERO
var terrain: Dictionary = {}  # Vector2i -> Zeichen
var crew: Array[CrewMember] = []
## Kachel -> Stärke 0..1
var fires: Dictionary = {}
## Verriegelte Luken: Kachel -> Fortschritt 0..1
var doors: Dictionary = {}
## Ziele: "person", "fund" -> Kachel
var targets: Dictionary = {}
var ship_tiles: Array[Vector2i] = []
var starts: Array[Vector2i] = []
## Lecks: Kachel -> Fortschritt des Flickens 0..1
var breaches: Dictionary = {}
var medkits: Array[Vector2i] = []
## Abgeschlossener Innenraum mit eigener Luft (leer = keiner) und seine Luft 0..1.
var air_rect := Rect2i()
var air := 1.0
var breaches_fixed := 0
## Fundstücke: Kachel -> Kennung (z. B. "logbuch_1")
var pickups: Dictionary = {}
## Aufgehobene Fundstücke (Kennungen in der Reihenfolge des Findens); `take_found` leert die Liste.
var found: Array[String] = []
## Prolog: Figuren fallen nicht unter 1 LP (der Prolog soll nicht scheitern).
var protected := false
## Faktor auf allen Schaden durch Gas, Feuer und Ersticken (Prolog: PROLOG_HURT_SCALE, kaum Schaden,
## damit niemand verletzt wird, während man noch einen Hinweis liest).
var hurt_scale := 1.0
const PROLOG_HURT_SCALE := 0.15
## Windstille: Gaswolken bleiben liegen, wo die Karte sie zeigt (Prolog: kein Gas, das unbemerkt
## auf die Figuren treibt, während ein Hinweis offen ist).
var calm := false
## Countdown in Sekunden (< 0 = aus), z. B. Näherungsalarm.
var alarm := -1.0
## Geöffnete Luken und gelöschte Brände seit Start (für Aufgaben im Prolog).
var doors_opened := 0
var fires_out := 0
## Gestorbene Figuren (ohne `protected`).
var lost: Array[CrewMember] = []
## Gaswolken: {cells: Array[Vector2i] (bei Quellen nach Abstand zur Quelle sortiert), vent: bool,
## filled: Anzahl gefüllter Kacheln, timer, phase}. Wo gerade Gas ist, steht in _gas.
var clouds: Array[Dictionary] = []
## Windrichtung der Karte (aus der Kennung, also fest je Planet).
var wind := Vector2i.RIGHT
var gas_time := 0.0
var _gas := {}


## Lädt eine feste Karte aus JSON ({"id", "name", "rows": [...]}).
static func load_json(path: String) -> PlanetState:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("Planetenkarte nicht lesbar: %s" % path)
		return null
	var p := PlanetState.new()
	p.id = str(data.get("id", path.get_file().get_basename()))
	p.display_name = str(data.get("name", p.id))
	p.set_rows(data.get("rows", []), data.get("pickups", []))
	var r: Array = data.get("air_rect", [])
	if r.size() == 4:
		p.air_rect = Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
		p.air = float(data.get("air", 0.05))
	return p


## Setzt eine Karte aus Bausteinen zusammen: Landeplatz links, `middle` zufällige Mittelstücke,
## ein Zielstück rechts. Alle Bausteine sind gleich hoch und haben in der Mittelzeile einen
## offenen Durchgang an beiden Rändern, darum ist das Ziel immer erreichbar (Test).
## `goal_id`: festes Zielstück (id aus "goal"), leer = zufällig.
static func generate(seed_value: int, middle := 2, blocks_path := BLOCKS_PATH, goal_id := "") -> PlanetState:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(blocks_path))
	if not data is Dictionary:
		push_error("Bausteine nicht lesbar: %s" % blocks_path)
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pick := func(kind: String) -> Array:
		return block_rows(pick_block(data.get(kind, []), rng), rng)
	var parts: Array = [pick.call("start")]
	for i in middle:
		parts.append(pick.call("middle"))
	var goal: Array = pick.call("goal")
	for g: Dictionary in data.get("goal", []):
		if goal_id != "" and str(g.get("id", "")) == goal_id:
			goal = g.get("rows", [])
	parts.append(goal)
	var rows: Array[String] = []
	var height: int = (parts[0] as Array).size()
	for y in height:
		var line := ""
		for part: Array in parts:
			line += str(part[y])
		rows.append(line)
	var p := PlanetState.new()
	p.id = "planet_%d" % seed_value
	p.display_name = str(data.get("name", ""))
	p.set_rows(rows)
	return p


## Baustein nach Gewicht (`weight`, Standard 1): die fordernden Stücke kommen öfter.
static func pick_block(list: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for b: Dictionary in list:
		total += float(b.get("weight", 1.0))
	var roll := rng.randf() * total
	for b: Dictionary in list:
		roll -= float(b.get("weight", 1.0))
		if roll < 0.0:
			return b
	return list.back()


## Zeilen eines Bausteins; `procedural` erzeugt ihn mit `rng` (labyrinth: maze_rows).
static func block_rows(block: Dictionary, rng: RandomNumberGenerator) -> Array:
	if str(block.get("procedural", "")) == "labyrinth":
		return maze_rows(rng)
	return block.get("rows", [])


## Labyrinth als Mittelstück (16 × 12): Irrgarten mit 1 Kachel breiten Gängen (Tiefensuche über
## 7 × 5 Zellen), dazu einige Querverbindungen, damit es mehrere Wege gibt; eine davon ist eine
## verriegelte Luke als Abkürzung. In Sackgassen liegen zwei Fundstücke, vor einem davon treibt
## eine kleine Gaswolke (Timing). Ein- und Ausgang wie bei allen Bausteinen in Zeile 6–8.
static func maze_rows(rng: RandomNumberGenerator) -> Array:
	const W := 16
	const H := 12
	const CW := 7
	const CH := 5
	var g: Array = []
	for y in H:
		var row: Array = []
		row.resize(W)
		row.fill("#")
		g.append(row)
	var cell := func(cx: int, cy: int) -> Vector2i: return Vector2i(1 + 2 * cx, 1 + 2 * cy)
	var seen := {}
	var stack: Array[Vector2i] = [Vector2i(0, 3)]
	seen[Vector2i(0, 3)] = true
	var c0: Vector2i = cell.call(0, 3)
	g[c0.y][c0.x] = "."
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	while not stack.is_empty():
		var cur: Vector2i = stack.back()
		var options: Array[Vector2i] = []
		for d in dirs:
			var n := cur + d
			if n.x >= 0 and n.y >= 0 and n.x < CW and n.y < CH and not seen.has(n):
				options.append(n)
		if options.is_empty():
			stack.pop_back()
			continue
		var nxt: Vector2i = options[rng.randi() % options.size()]
		seen[nxt] = true
		var a: Vector2i = cell.call(cur.x, cur.y)
		var b: Vector2i = cell.call(nxt.x, nxt.y)
		g[b.y][b.x] = "."
		g[(a.y + b.y) / 2][(a.x + b.x) / 2] = "."
		stack.append(nxt)
	# Querverbindungen: ein paar Wände zwischen Nachbarzellen öffnen, die erste wird eine Luke
	var walls: Array[Vector2i] = []
	for cy in CH:
		for cx in CW:
			var p: Vector2i = cell.call(cx, cy)
			if cx + 1 < CW and g[p.y][p.x + 1] == "#":
				walls.append(Vector2i(p.x + 1, p.y))
			if cy + 1 < CH and g[p.y + 1][p.x] == "#":
				walls.append(Vector2i(p.x, p.y + 1))
	for i in mini(4, walls.size()):
		var k := rng.randi() % walls.size()
		var w: Vector2i = walls[k]
		walls.remove_at(k)
		g[w.y][w.x] = "+" if i == 0 else "."
	# Ein- und Ausgang (Zeile 6–8 an beiden Rändern begehbar)
	for y in [6, 7, 8]:
		g[y][0] = "."
		g[y][W - 1] = "."
	g[7][W - 2] = "."
	# Sackgassen: Fundstücke, vor einem eine Gaswolke
	var ends: Array[Vector2i] = []
	for cy in CH:
		for cx in CW:
			var p: Vector2i = cell.call(cx, cy)
			if p == Vector2i(1, 7) or p == Vector2i(13, 7):
				continue
			var open := 0
			for d in dirs:
				if g[p.y + d.y][p.x + d.x] != "#":
					open += 1
			if open == 1:
				ends.append(p)
	if ends.is_empty():  # selten: alle Sackgassen durch Querverbindungen aufgelöst
		ends.append(cell.call(3, 0 if rng.randf() < 0.5 else CH - 1))
	for i in mini(2, ends.size()):
		var k := rng.randi() % ends.size()
		var e: Vector2i = ends[k]
		ends.remove_at(k)
		g[e.y][e.x] = "L"
		if i == 0:
			for d in dirs:
				if g[e.y + d.y][e.x + d.x] == ".":
					g[e.y + d.y][e.x + d.x] = "~"
					break
	var rows: Array = []
	for row: Array in g:
		rows.append("".join(row))
	return rows


func set_rows(rows: Array, pickup_ids: Array = []) -> void:
	var gas_cells := {}
	var vents: Array[Vector2i] = []
	terrain.clear()
	breaches.clear()
	medkits.clear()
	pickups.clear()
	found.clear()
	fires.clear()
	doors.clear()
	targets.clear()
	ship_tiles.clear()
	starts.clear()
	size = Vector2i(0, rows.size())
	for y in rows.size():
		var line := str(rows[y])
		size.x = maxi(size.x, line.length())
		for x in line.length():
			var t := Vector2i(x, y)
			var c := line[x]
			match c:
				"*":
					fires[t] = 1.0
					c = "."
				"+":
					doors[t] = 0.0
				"S":
					ship_tiles.append(t)
				"@":
					starts.append(t)
					c = "."
				"V":
					targets["person"] = t
				"Z":
					targets["fund"] = t
				"X":
					breaches[t] = 0.0
					c = "."
				"H":
					medkits.append(t)
				"L":
					pickups[t] = str(pickup_ids[pickups.size()]) if pickups.size() < pickup_ids.size() else "fund_%d" % pickups.size()
					c = "."
				"~":
					gas_cells[t] = true
					c = "."
				"Q":
					gas_cells[t] = true
					vents.append(t)
			terrain[t] = c
	_build_clouds(gas_cells, vents)


## Außenteam an die Startplätze stellen (der Reihe nach; ohne Startplätze neben das Schiff).
func add_crew(member: CrewMember) -> void:
	var idx := crew.size()
	var t: Vector2i = starts[idx] if idx < starts.size() else _free_near(ship_tiles[0] if not ship_tiles.is_empty() else Vector2i.ONE)
	member.tile = t
	member.home_tile = t
	member.path.clear()
	crew.append(member)


func char_at(t: Vector2i) -> String:
	return str(terrain.get(t, "#"))


func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < size.x and t.y < size.y


func is_walkable(t: Vector2i) -> bool:
	if not in_bounds(t) or doors.has(t):
		return false
	return not (char_at(t) in BLOCKED)


func is_gas(t: Vector2i) -> bool:
	return _gas.has(t)


## Wolken aus zusammenhängenden Gasfeldern; eine Wolke mit Quelle beginnt mit einer Kachel.
func _build_clouds(cells: Dictionary, vents: Array[Vector2i]) -> void:
	clouds.clear()
	gas_time = 0.0
	var dirs := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
	wind = dirs[absi(hash(id + str(size))) % 2 if size.x > size.y else absi(hash(id + str(size))) % 4]
	var seen := {}
	var starts_at: Array[Vector2i] = vents.duplicate()
	for t: Vector2i in cells:
		starts_at.append(t)
	for start: Vector2i in starts_at:
		if seen.has(start):
			continue
		var order: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		seen[start] = true
		while not queue.is_empty():  # Breitensuche: bei Quellen die Füllreihenfolge
			var cur: Vector2i = queue.pop_front()
			order.append(cur)
			for d in ShipLayout.DIRECTIONS:
				var n: Vector2i = cur + d
				if cells.has(n) and not seen.has(n):
					seen[n] = true
					queue.append(n)
		var vent := vents.has(start)
		clouds.append({"cells": order, "vent": vent, "filled": 1 if vent else order.size(), "timer": 0.0,
			"phase": clouds.size() * 1.9})
	_rebuild_gas()


## Versatz einer Wolke im Wind (Kacheln, nicht gerundet).
func cloud_offset(cloud: Dictionary) -> Vector2:
	if cloud.vent or calm:
		return Vector2.ZERO
	return Vector2(wind) * GAS_SWAY * sin(TAU * gas_time / GAS_PERIOD + float(cloud.phase))


## Kachel, auf der eine Wolkenzelle gerade liegt, oder (-1, -1), wenn Fels oder Wand sie aufhält.
func gas_tile(cloud: Dictionary, cell: Vector2i) -> Vector2i:
	var t := cell + Vector2i(cloud_offset(cloud).round())
	if not in_bounds(t) or char_at(t) in BLOCKED or doors.has(t):
		return Vector2i(-1, -1)
	return t


func _update_gas(delta: float) -> void:
	if clouds.is_empty():
		return
	gas_time += delta
	for cloud in clouds:
		if cloud.vent and cloud.filled < (cloud.cells as Array).size():
			cloud.timer += delta
			while cloud.timer >= VENT_FILL and cloud.filled < (cloud.cells as Array).size():
				cloud.timer -= VENT_FILL
				cloud.filled += 1
	_rebuild_gas()


func _rebuild_gas() -> void:
	_gas.clear()
	for cloud in clouds:
		var cells: Array = cloud.cells
		for i in int(cloud.filled):
			var t := gas_tile(cloud, cells[i])
			if t.x >= 0:
				_gas[t] = true


func neighbors(t: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in ShipLayout.DIRECTIONS:
		if is_walkable(t + d):
			out.append(t + d)
	return out


## Kürzester Weg (Breitensuche, 4 Richtungen). Leer, wenn unerreichbar oder schon da.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if from == to or not is_walkable(to):
		return empty
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == to:
			break
		for n in neighbors(cur):
			if not came.has(n):
				came[n] = cur
				queue.append(n)
	if not came.has(to):
		return empty
	var path: Array[Vector2i] = []
	var cur := to
	while cur != from:
		path.push_front(cur)
		cur = came[cur]
	return path


## Laufbefehl. Ist die Kachel blockiert (Luke, Fels, Person) oder schon Ziel einer anderen Figur,
## läuft die Figur auf die nächste freie, erreichbare Kachel daneben. Wahr bei Erfolg.
func order_move(member: CrewMember, tile: Vector2i) -> bool:
	var goal := tile
	var from := member.path[0] if member.is_moving() else member.tile
	if not is_walkable(goal) or _reserved(goal, member) or (goal != from and find_path(from, goal).is_empty()):
		goal = _free_near(tile, member)
	if goal == Vector2i(-1, -1) or Vector2(goal).distance_to(Vector2(tile)) > NEAR:
		# Liegt das Ziel hinter einer verriegelten Luke, läuft die Figur vor die Luke (und bricht sie auf).
		var at_door := _door_approach(member.path[0] if member.is_moving() else member.tile, tile, member)
		if at_door != Vector2i(-1, -1):
			goal = at_door
	if goal == Vector2i(-1, -1):
		return false
	var start := member.current_tile() if member.is_moving() else member.tile
	if member.is_moving():
		# Aus der Bewegung heraus: erst die angelaufene Kachel erreichen
		start = member.path[0]
		var rest := find_path(start, goal)
		if rest.is_empty() and start != goal:
			return false
		member.path = [start] as Array[Vector2i]
		member.path.append_array(rest)
		return true
	if goal == member.tile:
		return true
	var path := find_path(member.tile, goal)
	if path.is_empty():
		return false
	member.path = path
	member.step_progress = 0.0
	return true


## Kachel vor der ersten verriegelten Luke auf dem Weg zu `tile` (Luken als offen gedacht),
## sonst (-1, -1).
func _door_approach(from: Vector2i, tile: Vector2i, member: CrewMember) -> Vector2i:
	if doors.is_empty():
		return Vector2i(-1, -1)
	var saved := doors.duplicate()
	doors.clear()
	var path: Array[Vector2i] = []
	for t in [tile] + _adjacent(tile):
		if is_walkable(t):
			var p := find_path(from, t)
			if not p.is_empty() and (path.is_empty() or p.size() < path.size()):
				path = p
	doors = saved
	var prev := from
	for t in path:
		if doors.has(t):
			return prev if prev == from or not _reserved(prev, member) else Vector2i(-1, -1)
		prev = t
	return Vector2i(-1, -1)


func _reserved(t: Vector2i, except: CrewMember = null) -> bool:
	for m in crew:
		if m != except and m.destination() == t:
			return true
	return false


## Nächste begehbare, nicht reservierte Kachel um `t` (Ring um Ring), sonst (-1, -1).
func _free_near(t: Vector2i, member: CrewMember = null) -> Vector2i:
	var from := member.tile if member else Vector2i(-1, -1)
	for r in range(0, 6):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := t + Vector2i(dx, dy)
				if not is_walkable(c) or _reserved(c, member):
					continue
				if member and c != from and find_path(from, c).is_empty():
					continue
				var d := Vector2(c - t).length()
				if d < best_d:
					best_d = d
					best = c
		if best != Vector2i(-1, -1):
			return best
	return Vector2i(-1, -1)


## Figur, die der Position (in Kacheln) am nächsten ist, innerhalb `radius`.
func crew_near(pos: Vector2, radius: float) -> CrewMember:
	var best: CrewMember = null
	var best_d := radius
	for m in crew:
		var d := m.tile_position().distance_to(pos)
		if d <= best_d:
			best_d = d
			best = m
	return best


## Ist eine Figur nahe am Ziel ("person", "fund")?
func someone_near(target: String) -> bool:
	if not targets.has(target):
		return false
	for m in crew:
		if not m.is_moving() and Vector2(m.tile).distance_to(Vector2(targets[target])) <= NEAR:
			return true
	return false


## Alle Figuren stehen auf dem Landeplatz oder direkt daneben.
func all_aboard() -> bool:
	if crew.is_empty():
		return false
	for m in crew:
		if m.is_moving() or not _at_ship(m.tile):
			return false
	return true


func _at_ship(t: Vector2i) -> bool:
	for s in ship_tiles:
		if absi(s.x - t.x) + absi(s.y - t.y) <= 1:
			return true
	return false


func update(delta: float) -> void:
	if alarm > 0.0:
		alarm = maxf(alarm - delta, 0.0)
	_update_air(delta)
	_update_gas(delta)
	for m in crew:
		m.update(delta)
		m.activity = ""
	for m: CrewMember in crew.duplicate():
		var t := m.current_tile()
		if pickups.has(t):
			found.append(pickups[t])
			pickups.erase(t)
		if is_gas(t) and m.breathes():
			_hurt(m, GAS_DPS * delta)
		if fires.has(t):
			_hurt(m, FIRE_DPS * m.fire_factor() * delta)
		if is_inside(t) and air < AIR_LOW and m.breathes():
			_hurt(m, SUFFOCATE_DPS * delta)
		if m.is_moving():
			continue
		if medkits.has(t) and m.hp < m.max_hp:
			m.hp = minf(m.hp + HEAL_DPS * m.medbay_factor() * delta, m.max_hp)
			m.set_activity("heilen", t)
			continue
		_work(m, delta)


func is_inside(t: Vector2i) -> bool:
	return air_rect.has_area() and air_rect.has_point(t)


func _update_air(delta: float) -> void:
	if not air_rect.has_area():
		return
	var leaking := false
	for b: Vector2i in breaches:
		if is_inside(b):
			leaking = true
	if leaking:
		air = maxf(air - AIR_LEAK * delta, 0.0)
	elif not _inside_closed():
		air = minf(air + AIR_INFLOW * delta, 1.0)


## Ist der Innenraum noch durch eine verriegelte Luke verschlossen?
func _inside_closed() -> bool:
	for d: Vector2i in doors:
		for n in _adjacent(d):
			if is_inside(n):
				return true
	return false


func has_air() -> bool:
	return not air_rect.has_area() or air >= AIR_LOW * 2.0


## Stehende Figuren löschen Brände auf oder neben ihrer Kachel, flicken Lecks und brechen
## benachbarte Luken auf (in dieser Reihenfolge, wie an Bord eine Aufgabe nach der anderen).
func _work(m: CrewMember, delta: float) -> void:
	for t: Vector2i in [m.tile] + _adjacent(m.tile):
		if fires.has(t):
			m.set_activity("loeschen", t)
			fires[t] = float(fires[t]) - EXTINGUISH_RATE * m.repair_factor() * delta
			if fires[t] <= 0.0:
				fires.erase(t)
				fires_out += 1
			return
	for t: Vector2i in [m.tile] + _adjacent(m.tile):
		if breaches.has(t):
			m.set_activity("flicken", t)
			breaches[t] = float(breaches[t]) + m.repair_factor() * delta / BREACH_TIME
			if breaches[t] >= 1.0:
				breaches.erase(t)
				breaches_fixed += 1
			return
	for t in _adjacent(m.tile):
		if doors.has(t):
			m.set_activity("aufbrechen", t)
			doors[t] = float(doors[t]) + delta / DOOR_TIME
			if doors[t] >= 1.0:
				doors.erase(t)
				terrain[t] = "."
				doors_opened += 1
			return


func _adjacent(t: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in ShipLayout.DIRECTIONS:
		out.append(t + d)
	return out


func _hurt(m: CrewMember, amount: float) -> void:
	m.hp = maxf(m.hp - amount * hurt_scale, 1.0 if protected else 0.0)
	if m.hp <= 0.0:
		crew.erase(m)
		lost.append(m)


## Gefundene Fundstücke seit dem letzten Aufruf.
func take_found() -> Array[String]:
	var out := found.duplicate()
	found.clear()
	return out


## Erreicht jede Startkachel das Ziel? (Prüfung für feste und erzeugte Karten.)
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if starts.is_empty():
		errors.append("kein Startplatz (@)")
	if ship_tiles.is_empty():
		errors.append("kein Landeplatz (S)")
	var goal_tiles: Array[Vector2i] = []
	for key: String in targets:
		goal_tiles.append(targets[key])
	if goal_tiles.is_empty():
		errors.append("kein Ziel (V oder Z)")
	# Luken zählen als offen: Die Crew kann sie öffnen.
	var saved := doors.duplicate()
	doors.clear()
	for s in starts:
		for g in goal_tiles:
			var reach := false
			for n in _adjacent(g) + [g]:
				if is_walkable(n) and (n == s or not find_path(s, n).is_empty()):
					reach = true
					break
			if not reach:
				errors.append("Ziel %s von %s nicht erreichbar" % [g, s])
	doors = saved
	return errors
