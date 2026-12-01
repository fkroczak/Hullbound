class_name PlanetView
extends Node2D
## Zeichnet eine PlanetState-Karte in Draufsicht (14-px-Kacheln, feste Palette) und nimmt Befehle
## an wie das Schiff: Figur antippen wählt sie, mit gewählter Figur gilt ein Tipp als Laufbefehl.
## Boden, Fels, Luke, Leck und Medkit sind prozedural gezeichnet; Kisten, Kristalladern, Wrack- und
## Kapselwände und Giftgas kommen aus dem Kachelatlas (tools/artgen/objects.py), Crew und die
## sterbende Person aus den Crew-Sprites (CrewArt), das Schiff aus der Schiffsgrafik.

signal selection_changed(member: CrewMember)

const TS := PlanetState.TILE
const HIT_RADIUS := 0.8
## Gelandet ist das Landungsshuttle des Frachters (der Frachter bleibt im Orbit), in Originalgröße
## und so pixelig wie die Figuren (tools/artgen/shuttle.py).
const SHIP_TEXTURE := preload("res://assets/ships/shuttle.png")
## Kachelatlas (14 px): Zeile 0 Kiste, offene Kiste, drei Kristalladern; Zeile 1 Wrackwand und
## Zeile 2 Kapselwand je Nachbarmaske (1 oben, 2 rechts, 4 unten, 8 links); Zeilen 3–4 Gas-Frames
## (je Frame ein Block aus 2 × 2 Kacheln).
const TILES := preload("res://assets/ui/planet_tiles.png")
const ATLAS_CRATE := Vector2i(0, 0)
const ATLAS_CRATE_OPEN := Vector2i(1, 0)
const ATLAS_CRYSTAL := 2
const ATLAS_WRECK_ROW := 1
const ATLAS_POD_ROW := 2
const ATLAS_GAS_ROW := 3
const GAS_FRAMES := 4
# Farben aus art/palette/hullbound.gpl
const GROUND := [Color("#5E3614"), Color("#6E4430"), Color("#7F4C1E")]
const GROUND_DUST := Color("#B07A3C")
const GROUND_DARK := Color("#3A2009")
const ROCK := Color("#424A56")
const ROCK_HI := Color("#747D8A")
const ROCK_LO := Color("#2A2F3A")
const WALL := Color("#8E97A4")
const WALL_LO := Color("#5A6370")
const FLOOR_IN := Color("#2B3249")
const DOOR := Color("#C4CAD3")
const MED_BG := Color("#E6EAF0")
const MED_CROSS := Color("#639922")
const SELECT := Color("#5DCAA5")
const LOW_AIR := HudStyle.COLOR_AIR
const PICKUP := Color("#85B7EB")
const FIRE_COLORS := [Color("#D85A30"), Color("#EF9F27"), Color("#FDE6BF")]
const OUTLINE := Color("#0A0B16")

var planet: PlanetState
var selected: CrewMember
## Zuletzt mit einem Laufbefehl versehene Figur (Prolog: Aufgabe „bewegen“).
var last_order: CrewMember
## Die Person am Ziel „person“ lebt noch / hält den Kristall noch.
var person_alive := true
var person_has_crystal := true
var person_species := "veyari"
## Fundstelle (Ziel „fund“) schon geborgen: Kiste steht offen, kein Peilsignal mehr.
var fund_taken := false
var _sprites := {}  # CrewMember -> Sprite2D
## Kacheln mit Fundstück seit dem Laden: Aufgehobene bleiben als offene Kiste liegen.
var _crates: Array[Vector2i] = []
var _time := 0.0
var _pressed := false


func setup(p: PlanetState) -> void:
	for s: Sprite2D in _sprites.values():
		s.queue_free()
	_sprites.clear()
	planet = p
	_crates.assign(p.pickups.keys())
	selected = null
	last_order = null


func get_size() -> Vector2:
	return Vector2(planet.size * TS) if planet else Vector2.ZERO


func tile_center(t: Vector2) -> Vector2:
	return t * TS + Vector2(TS, TS) / 2.0


func _process(delta: float) -> void:
	_time += delta
	if planet:
		_sync_crew()
	queue_redraw()


func _sync_crew() -> void:
	for m in planet.crew:
		if not _sprites.has(m):
			var s := Sprite2D.new()
			CrewArt.setup_sprite(s, CrewArt.sheet_of(m.species, m.gender, m.look))
			add_child(s)
			_sprites[m] = s
	for m: CrewMember in _sprites.keys():
		var s: Sprite2D = _sprites[m]
		if not planet.crew.has(m):
			_sprites.erase(m)
			s.queue_free()
			if m == selected:
				select(null)
			continue
		s.position = tile_center(m.tile_position()).round()
		s.frame = CrewArt.frame_of(s, m, _time)
		if m.is_moving() and int(floor(m.step_progress * 2.0)) % 2 == 1:
			s.position.y -= 1.0
		match m.activity:
			"loeschen":
				s.position.x += -1.0 if fmod(_time * 10.0, 1.0) < 0.5 else 0.0


func select(m: CrewMember) -> void:
	selected = m
	selection_changed.emit(m)


func _draw() -> void:
	if not planet:
		return
	for y in planet.size.y:
		for x in planet.size.x:
			_draw_tile(Vector2i(x, y))
	_draw_air()
	_draw_ship()
	for t: Vector2i in planet.medkits:
		_draw_medkit(t)
	for t: Vector2i in _crates:
		if not planet.pickups.has(t):
			_atlas(t, ATLAS_CRATE_OPEN)
	for t: Vector2i in planet.pickups:
		_draw_pickup(t)
	for t: Vector2i in planet.breaches:
		_draw_breach(t)
	for t: Vector2i in planet.doors:
		_draw_door(t)
	_draw_fires()
	_draw_fund()
	_draw_person()
	_draw_gas()
	# Laufziele und Auswahl
	for m in planet.crew:
		if m.is_moving():
			_corners(tile_center(Vector2(m.destination())), SELECT if m == selected else Color(SELECT, 0.5))
	if selected:
		var r := Rect2(tile_center(selected.tile_position()).round() - Vector2(7, 7), Vector2(14, 14))
		draw_rect(r, SELECT, false, 1.0)
	_draw_crew_info()


## Pseudozufall je Kachel (gleich bei jedem Zeichnen).
func _noise(t: Vector2i, k := 0) -> int:
	return absi(hash(Vector3i(t.x, t.y, k))) % 1000


func _draw_tile(t: Vector2i) -> void:
	var p := Vector2(t * TS)
	var c := planet.char_at(t)
	var ground: Color = GROUND[_noise(t) % GROUND.size()]
	if planet.is_inside(t) or c == "V":
		draw_rect(Rect2(p, Vector2(TS, TS)), FLOOR_IN)
		draw_rect(Rect2(p, Vector2(TS, 1)), Color(WALL_LO, 0.5))
	else:
		draw_rect(Rect2(p, Vector2(TS, TS)), ground)
		# Staubkörner und Geröll
		for k in 3:
			var n := _noise(t, k + 1)
			var q := p + Vector2(n % 12 + 1, (n / 12) % 12 + 1)
			draw_rect(Rect2(q, Vector2.ONE), GROUND_DUST if k == 0 else GROUND_DARK)
		if c == ",":
			draw_rect(Rect2(p + Vector2(4, 7), Vector2(3, 2)), ROCK_HI)
			draw_rect(Rect2(p + Vector2(5, 9), Vector2(3, 1)), ROCK_LO)
	match c:
		"#":
			draw_rect(Rect2(p, Vector2(TS, TS)), ROCK)
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(TS - 4, 2)), ROCK_HI)
			draw_rect(Rect2(p + Vector2(2, TS - 3), Vector2(TS - 2, 3)), ROCK_LO)
			if _noise(t) % 3 == 0:
				draw_rect(Rect2(p + Vector2(6, 5), Vector2(3, 3)), ROCK_LO)
		"=":
			var mask := 0
			for i in 4:
				if planet.char_at(t + [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT][i]) == "=":
					mask |= 1 << i
			_atlas(t, Vector2i(mask, ATLAS_POD_ROW if _is_pod_wall(t) else ATLAS_WRECK_ROW))
		"K":
			_atlas(t, Vector2i(ATLAS_CRYSTAL + _noise(t) % 3, 0))
			if fmod(_time + _noise(t) * 0.01, 3.0) < 0.15:
				draw_rect(Rect2(p + Vector2(4 + _noise(t, 5) % 6, 3), Vector2(1, 1)), Color.WHITE)


## Kachel aus dem Atlas an Kachel t zeichnen.
func _atlas(t: Vector2i, cell: Vector2i, modulate := Color.WHITE) -> void:
	draw_texture_rect_region(TILES, Rect2(Vector2(t * TS), Vector2(TS, TS)), Rect2(Vector2(cell * TS), Vector2(TS, TS)), modulate)


## Wand der Rettungskapsel (grenzt an den Innenraum mit Luft) statt Wrackwand.
func _is_pod_wall(t: Vector2i) -> bool:
	if not planet.air_rect.has_area():
		return false
	return planet.air_rect.grow(1).has_point(t)


## Giftgas: nahtlos kachelnder Schleier aus dem Atlas (Muster über 2 × 2 Kacheln), alle Kacheln im
## selben Takt. Die Wolken treiben im Wind (PlanetState.cloud_offset) und werden dabei stufenlos
## verschoben gezeichnet, das Muster wandert mit; wo Fels sie aufhält, bleibt die Kachel frei.
## Gasquellen: Riss im Boden mit aufsteigenden Blasen.
func _draw_gas() -> void:
	var frame := int(_time * 2.5) % GAS_FRAMES
	var alpha := 0.7 + 0.1 * sin(_time * 1.3)
	for cloud: Dictionary in planet.clouds:
		var off: Vector2 = planet.cloud_offset(cloud) * TS
		var cells: Array = cloud.cells
		if cloud.vent:
			_draw_vent(cells[0])
		for i in int(cloud.filled):
			var cell: Vector2i = cells[i]
			if planet.gas_tile(cloud, cell).x < 0:
				continue
			var a := alpha
			if cloud.vent and i == int(cloud.filled) - 1:
				a *= clampf(float(cloud.timer) / PlanetState.VENT_FILL, 0.2, 1.0)  # neue Kachel blendet ein
			var cell_art := Vector2i(frame * 2 + posmod(cell.x, 2), ATLAS_GAS_ROW + posmod(cell.y, 2))
			draw_texture_rect_region(TILES, Rect2((Vector2(cell * TS) + off).round(), Vector2(TS, TS)),
				Rect2(Vector2(cell_art * TS), Vector2(TS, TS)), Color(1, 1, 1, a))


func _draw_vent(t: Vector2i) -> void:
	var p := Vector2(t * TS)
	draw_rect(Rect2(p + Vector2(3, 6), Vector2(8, 2)), ROCK_LO)
	draw_rect(Rect2(p + Vector2(5, 5), Vector2(4, 4)), Color("#07080F"))
	for k in 3:
		var phase := fmod(_time * 0.8 + k / 3.0, 1.0)
		var b := p + Vector2(5 + k * 2, 7 - phase * 8)
		draw_rect(Rect2(b.round(), Vector2(1, 1)), Color("#97C459", 1.0 - phase))


func _draw_air() -> void:
	if not planet.air_rect.has_area() or planet.has_air():
		return
	var r := planet.air_rect
	var alpha := (0.18 + 0.1 * sin(_time * 4.0)) * (1.0 - planet.air)
	draw_rect(Rect2(Vector2(r.position * TS), Vector2(r.size * TS)), Color(LOW_AIR, alpha))


func _draw_ship() -> void:
	if planet.ship_tiles.is_empty():
		return
	var lo: Vector2i = planet.ship_tiles[0]
	var hi: Vector2i = planet.ship_tiles[0]
	for t in planet.ship_tiles:
		lo = Vector2i(mini(lo.x, t.x), mini(lo.y, t.y))
		hi = Vector2i(maxi(hi.x, t.x), maxi(hi.y, t.y))
	var area := Rect2(Vector2(lo * TS), Vector2((hi - lo + Vector2i.ONE) * TS))
	# Landeplatz: dunkler Kreis aus Brandspuren
	draw_rect(area.grow(-2), Color(GROUND_DARK, 0.6))
	var s := SHIP_TEXTURE.get_size()
	var pos := (area.get_center() - s / 2.0).round()
	draw_texture(SHIP_TEXTURE, pos)


func _draw_medkit(t: Vector2i) -> void:
	var p := Vector2(t * TS) + Vector2(2, 2)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(12, 12)), OUTLINE)
	draw_rect(Rect2(p, Vector2(10, 10)), MED_BG)
	draw_rect(Rect2(p + Vector2(4, 2), Vector2(2, 6)), MED_CROSS)
	draw_rect(Rect2(p + Vector2(2, 4), Vector2(6, 2)), MED_CROSS)


## Fundstück: Bergungskiste mit blinkendem Peilsignal darüber.
func _draw_pickup(t: Vector2i) -> void:
	_atlas(t, ATLAS_CRATE)
	var c := tile_center(Vector2(t)).round()
	if fmod(_time + _noise(t) * 0.001, 1.0) < 0.5:
		draw_rect(Rect2(c + Vector2(-1, -9), Vector2(2, 1)), Color(PICKUP, 0.8))
		draw_rect(Rect2(c + Vector2(-2, -10), Vector2(4, 1)), Color(PICKUP, 0.35))


func _draw_breach(t: Vector2i) -> void:
	var c := tile_center(Vector2(t)).round()
	draw_rect(Rect2(c + Vector2(-3, -2), Vector2(6, 4)), WALL)
	draw_rect(Rect2(c + Vector2(-2, -3), Vector2(4, 6)), WALL)
	draw_rect(Rect2(c + Vector2(-2, -1), Vector2(4, 2)), Color("#07080F"))
	draw_rect(Rect2(c + Vector2(-1, -2), Vector2(2, 4)), Color("#07080F"))
	var prog: float = planet.breaches[t]
	if prog > 0.0:
		_bar(c + Vector2(-6, 6), prog, FIRE_COLORS[1])


func _draw_door(t: Vector2i) -> void:
	var p := Vector2(t * TS)
	draw_rect(Rect2(p, Vector2(TS, TS)), WALL_LO)
	draw_rect(Rect2(p + Vector2(4, 1), Vector2(6, TS - 2)), DOOR)
	draw_rect(Rect2(p + Vector2(6, 2), Vector2(2, TS - 4)), WALL_LO)
	var blink := fmod(_time, 1.0) < 0.5
	draw_rect(Rect2(p + Vector2(5, 3), Vector2(1, 1)), Color("#E24B4A") if blink else Color("#5E1919"))
	var prog: float = planet.doors[t]
	if prog > 0.0:
		_bar(p + Vector2(1, -3), prog, FIRE_COLORS[1])


func _draw_fires() -> void:
	for t: Vector2i in planet.fires:
		var strength: float = clampf(planet.fires[t], 0.0, 1.0)
		var c := tile_center(Vector2(t)).round()
		draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), Color(FIRE_COLORS[0], 0.15 + 0.1 * strength))
		var phase := float(t.x * 7 + t.y * 13)
		for k in 3:
			var x := c.x - 5.0 + k * 4.0
			var wobble := 0.6 + 0.4 * sin(_time * 9.0 + phase + k * 2.1)
			var h := roundf((3.0 + 6.0 * strength) * wobble)
			var base := c.y + 5.0
			draw_rect(Rect2(x, base - h, 3, h), FIRE_COLORS[0])
			draw_rect(Rect2(x + 1, base - roundf(h * 0.7), 1, roundf(h * 0.7)), FIRE_COLORS[1])
			draw_rect(Rect2(x + 1, base - roundf(h * 0.35), 1, roundf(h * 0.35)), FIRE_COLORS[2])


## Fundstelle (Ziel „fund“): große Bergungskiste mit goldenem Rahmen und pulsierendem Peilsignal,
## damit man sieht, dass im Raum etwas zu holen ist. Nach dem Bergen offen und ohne Signal.
func _draw_fund() -> void:
	if not planet.targets.has("fund"):
		return
	var t: Vector2i = planet.targets["fund"]
	var c := tile_center(Vector2(t)).round()
	var gold := Color("#FAC775")
	draw_rect(Rect2(c + Vector2(-6, 3), Vector2(13, 3)), Color(0, 0, 0, 0.35))  # Schatten
	_atlas(t, ATLAS_CRATE_OPEN if fund_taken else ATLAS_CRATE)
	draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), Color(gold, 0.5 if fund_taken else 0.9), false, 1.0)
	if fund_taken:
		return
	var pulse := 0.5 + 0.5 * sin(_time * 4.0)
	draw_rect(Rect2(c - Vector2(7, 7), Vector2(14, 14)), Color(gold, 0.12 + 0.18 * pulse))
	draw_rect(Rect2(c + Vector2(-1, -11), Vector2(2, 2)), Color(gold, 0.6 + 0.4 * pulse))
	draw_rect(Rect2(c + Vector2(-3, -13), Vector2(6, 1)), Color(gold, 0.25 * pulse))


## Die sterbende Person liegt (Sprite um 90° gedreht); der Kristall pulsiert in ihrer Hand.
func _draw_person() -> void:
	if not planet.targets.has("person"):
		return
	var t: Vector2i = planet.targets["person"]
	var c := tile_center(Vector2(t)).round()
	var tint := Color.WHITE if person_alive else Color(0.55, 0.58, 0.65)
	draw_rect(Rect2(c + Vector2(-7, 2), Vector2(14, 4)), Color(0, 0, 0, 0.3))
	draw_set_transform(c, -PI / 2.0)
	draw_texture_rect_region(CrewArt.sheet(person_species), Rect2(Vector2(-8, -8), Vector2(16, 16)), Rect2(0, 0, 16, 16), tint)
	draw_set_transform(Vector2.ZERO)
	if person_has_crystal:
		var pulse := 0.5 + 0.5 * sin(_time * (2.0 + (0.0 if person_alive else 0.0)) + sin(_time * 7.0))
		draw_rect(Rect2(c + Vector2(4, -1), Vector2(3, 3)), Color(PICKUP, 0.3 + 0.4 * pulse))
		draw_rect(Rect2(c + Vector2(5, 0), Vector2(1, 1)), Color.WHITE)


## Über den Figuren: Tätigkeitssymbol, Kapitänsstern, Lebensbalken bei Verletzung.
func _draw_crew_info() -> void:
	for m in planet.crew:
		var head := tile_center(m.tile_position()).round()
		if m.activity != "":
			ActivityIcons.draw(self, head + Vector2(-3, -18 + (1 if fmod(_time * 2.0, 1.0) < 0.5 else 0)), m.activity)
		if m.is_captain():
			HudStyle.star(self, head + Vector2(3, -9))
		if m.hp < m.max_hp:
			var ratio := m.hp / m.max_hp
			var color := Color("#5DCAA5") if ratio > 0.6 else (Color("#FAC775") if ratio > 0.3 else Color("#E24B4A"))
			_bar(head + Vector2(-5, -10), ratio, color)


func _bar(p: Vector2, ratio: float, color: Color) -> void:
	draw_rect(Rect2(p, Vector2(10, 2)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(p, Vector2(roundf(10 * clampf(ratio, 0.0, 1.0)), 2)), color)


func _corners(center: Vector2, color: Color) -> void:
	var p := center - Vector2(7, 7)
	for corner in [p, p + Vector2(11, 0), p + Vector2(0, 13), p + Vector2(11, 13)]:
		draw_rect(Rect2(corner, Vector2(3, 1)), color)
	for corner in [p, p + Vector2(0, 11), p + Vector2(13, 0), p + Vector2(13, 11)]:
		draw_rect(Rect2(corner, Vector2(1, 3)), color)


func _unhandled_input(event: InputEvent) -> void:
	if not planet or not visible or not (event is InputEventMouseButton):
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		select(null)
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var local: Vector2 = (make_input_local(event) as InputEventMouseButton).position
	if not Rect2(Vector2.ZERO, get_size()).grow(4).has_point(local):
		return
	get_viewport().set_input_as_handled()
	if event.pressed:
		_pressed = true
	elif _pressed:
		_pressed = false
		tap(local)


## Antippen relativ zur Karte (auch für Tests und andere Eingabearten).
func tap(local: Vector2) -> void:
	var in_tiles := local / TS - Vector2(0.5, 0.5)
	var near := planet.crew_near(in_tiles, HIT_RADIUS)
	if near:
		Sfx.play("crew_select")
		select(null if near == selected else near)
		return
	if selected == null:
		return
	var tile := Vector2i((local / TS).floor())
	if planet.order_move(selected, tile):
		Sfx.play("crew_order")
		last_order = selected
	else:
		Sfx.play("ui_deny")
