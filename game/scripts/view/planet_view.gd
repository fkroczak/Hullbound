class_name PlanetView
extends Node2D
## Zeichnet eine PlanetState-Karte in Draufsicht (14-px-Kacheln, feste Palette) und nimmt Befehle
## an wie das Schiff: Figur antippen wählt sie, mit gewählter Figur gilt ein Tipp als Laufbefehl.
## Alles prozedural gezeichnet (Boden, Fels, Gas, Wrack, Luke, Leck, Medkit, Kristalle); Crew und
## die sterbende Person nutzen die Crew-Sprites (CrewArt), das Schiff die Schiffsgrafik.

signal selection_changed(member: CrewMember)

const TS := PlanetState.TILE
const FRAME_BY_FACING := {Vector2i.DOWN: 0, Vector2i.UP: 1, Vector2i.LEFT: 2, Vector2i.RIGHT: 3}
const HIT_RADIUS := 0.8
const SHIP_TEXTURE := preload("res://assets/ships/mensch_frachter.png")
# Farben aus art/palette/hullbound.gpl
const GROUND := [Color("#5E3614"), Color("#6E4430"), Color("#7F4C1E")]
const GROUND_DUST := Color("#B07A3C")
const GROUND_DARK := Color("#3A2009")
const ROCK := Color("#424A56")
const ROCK_HI := Color("#747D8A")
const ROCK_LO := Color("#2A2F3A")
const GAS := Color("#639922")
const GAS_HI := Color("#C0DD97")
const WALL := Color("#8E97A4")
const WALL_LO := Color("#5A6370")
const FLOOR_IN := Color("#2B3249")
const DOOR := Color("#C4CAD3")
const CRYSTAL := Color("#7F77DD")
const CRYSTAL_HI := Color("#CECBF6")
const MED_BG := Color("#E6EAF0")
const MED_CROSS := Color("#639922")
const SELECT := Color("#5DCAA5")
const LOW_AIR := Color("#D4537E")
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
var _sprites := {}  # CrewMember -> Sprite2D
var _time := 0.0
var _pressed := false


func setup(p: PlanetState) -> void:
	for s: Sprite2D in _sprites.values():
		s.queue_free()
	_sprites.clear()
	planet = p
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
			s.texture = CrewArt.sheet_of(m.species, m.gender, m.look)
			s.hframes = 4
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
		s.frame = FRAME_BY_FACING.get(m.facing, 0)
		match m.activity:
			"flicken", "aufbrechen":
				if fmod(_time * 6.0, 1.0) < 0.5:
					s.position += Vector2(m.facing)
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
	for t: Vector2i in planet.pickups:
		_draw_pickup(t)
	for t: Vector2i in planet.breaches:
		_draw_breach(t)
	for t: Vector2i in planet.doors:
		_draw_door(t)
	_draw_fires()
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
			draw_rect(Rect2(p, Vector2(TS, TS)), WALL)
			draw_rect(Rect2(p + Vector2(0, TS - 3), Vector2(TS, 3)), WALL_LO)
			draw_rect(Rect2(p + Vector2(3, 4), Vector2(2, 2)), WALL_LO)  # Niete
			draw_rect(Rect2(p + Vector2(9, 4), Vector2(2, 2)), WALL_LO)
		"K":
			var base := p + Vector2(3, 12)
			for k in 3:
				var h := 5 + (_noise(t, k) % 5)
				var x := base.x + k * 3
				draw_rect(Rect2(x, base.y - h, 3, h), CRYSTAL)
				draw_rect(Rect2(x, base.y - h, 1, h - 1), CRYSTAL_HI)
			if fmod(_time + _noise(t) * 0.01, 3.0) < 0.15:
				draw_rect(Rect2(p + Vector2(5, 2), Vector2(1, 1)), Color.WHITE)


func _draw_gas() -> void:
	for t: Vector2i in planet.terrain:
		if not planet.is_gas(t):
			continue
		var p := Vector2(t * TS)
		var wave := 0.5 + 0.5 * sin(_time * 1.3 + t.x * 0.7 + t.y * 1.1)
		draw_rect(Rect2(p, Vector2(TS, TS)), Color(GAS, 0.28 + 0.12 * wave))
		for k in 2:
			var n := _noise(t, k + 7)
			var drift := fmod(_time * (3.0 + k) + n, float(TS))
			var q := p + Vector2(fmod(n % 13 + drift, TS - 2), (n / 13) % 12)
			draw_rect(Rect2(q.floor(), Vector2(2, 1)), Color(GAS_HI, 0.55))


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
	var s := SHIP_TEXTURE.get_size() * 0.25
	var pos := (area.get_center() - s / 2.0).round()
	draw_rect(Rect2(pos + Vector2(3, s.y - 4), Vector2(s.x - 6, 5)), Color(0, 0, 0, 0.35))  # Schatten
	draw_texture_rect(SHIP_TEXTURE, Rect2(pos, s), false)


func _draw_medkit(t: Vector2i) -> void:
	var p := Vector2(t * TS) + Vector2(2, 2)
	draw_rect(Rect2(p - Vector2.ONE, Vector2(12, 12)), OUTLINE)
	draw_rect(Rect2(p, Vector2(10, 10)), MED_BG)
	draw_rect(Rect2(p + Vector2(4, 2), Vector2(2, 6)), MED_CROSS)
	draw_rect(Rect2(p + Vector2(2, 4), Vector2(6, 2)), MED_CROSS)


func _draw_pickup(t: Vector2i) -> void:
	var c := tile_center(Vector2(t)).round()
	var bob := 1.0 if fmod(_time * 2.0, 1.0) < 0.5 else 0.0
	draw_rect(Rect2(c + Vector2(-3, -3 - bob), Vector2(6, 5)), OUTLINE)
	draw_rect(Rect2(c + Vector2(-2, -2 - bob), Vector2(4, 3)), PICKUP)
	if fmod(_time, 1.0) < 0.5:
		draw_rect(Rect2(c + Vector2(-1, -6 - bob), Vector2(2, 1)), Color(PICKUP, 0.8))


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
