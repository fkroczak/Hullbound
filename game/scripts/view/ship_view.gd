class_name ShipView
extends Node2D
## Zeichnet ein ShipState und übersetzt Antippen in Befehle.
## Die Spiellogik liegt in ShipState; hier passiert nur Darstellung und Eingabe.
##
## Eigenes Schiff (hostile = false):
## - Figur antippen wählt sie aus (Trefferbereich etwas größer als die Figur).
## - Danach eine freie Kachel antippen: Die Figur läuft genau dorthin, die Auswahl endet.
##   Der Zielraum blinkt zur Bestätigung grün auf und bleibt grün umrandet, bis sie angekommen ist.
## - Auf einer besetzten Kachel gedrückt halten: Die Figur geht dorthin, wer dort steht, weicht aus.
## - Die ausgewählte Figur erneut antippen oder neben das Schiff tippen hebt die Auswahl auf.
## - Tür oder Luftschleuse antippen öffnet bzw. schließt sie.
##
## Teleporter-Auswahl (pick_mode): Eine Figur antippen meldet crew_picked statt sie zu wählen;
## `marked` sind die Leute, die mitbeamen (blauer Rahmen).
##
## Gegnerschiff (hostile = true): Einen Raum antippen meldet room_tapped (Ziel wählen). Eigene Leute
## drüben (`own_away`) lassen sich antippen und auswählen (away_selected); der nächste Raum ist dann
## ihr Ziel.
## Fadenkreuze zeigen die Ziele der eigenen Waffen mit ihrer Nummer.
## Was man im Gegnerschiff sieht, hängt an den eigenen Sensoren (`sensor_level`):
## 0 = nur der Grundriss, 1 = welcher Raum welches System ist (Symbole, Konsolen),
## 2 = zusätzlich die Besatzung, 3 = zusätzlich die Energie je System.

signal selection_changed(member: CrewMember, room_idx: int)
signal room_tapped(room_idx: int)
signal hatch_toggled(kind: String, open: bool)
## Teleporter-Auswahl: Figur angetippt (nur mit pick_mode).
signal crew_picked(member: CrewMember)
## Gegnerschiff: eigene Person drüben angetippt (null = Auswahl aufgehoben).
signal away_selected(member: CrewMember)

const COLOR_SELECTED := Color("#5DCAA5")
## Rahmen um Leute, die beim Teleporter mitkommen, und um eigene Leute drüben.
const COLOR_BEAM := Color("#85B7EB")
const COLOR_TARGET := Color("#9FE1CB")
## Grüner Rahmen um den Raum, in den eine Figur geschickt wurde.
const COLOR_ORDER := Color("#5DCAA5")
## So lange blinkt der Zielraum nach einem Laufbefehl kräftig (Sekunden).
const ORDER_FLASH := 1.2
const COLOR_ROOM := Color(1, 1, 1, 0.10)
const COLOR_ROOM_EDGE := Color(1, 1, 1, 0.45)
const COLOR_CONSOLE_FREE := Color("#5A6370")
const COLOR_CONSOLE_MANNED := Color("#5DCAA5")
const COLOR_DAMAGE := Color("#E24B4A")
const COLOR_REPAIR := Color("#FAC775")
const COLOR_AIM := Color("#E24B4A")
const COLOR_SHIELD := Color("#85B7EB")
const COLOR_SHIELD_CORE := Color("#D3E6F8")
const FLAME_PLAYER := [Color("#378ADD"), Color("#D3E6F8")]
const FLAME_ENEMY := [Color("#D85A30"), Color("#FDE6BF")]
const SHIELD_SEGMENTS := 56
## Trefferradius für Figuren in Kacheln (0,5 wäre genau die Kachel).
const HIT_RADIUS := 0.75
## Trefferradius für Türen und Luftschleusen in Pixeln.
const DOOR_HIT := 4.5
const AIRLOCK_HIT := 6.0
const COLOR_DOOR := Color("#C4CAD3")
const COLOR_DOOR_EDGE := Color("#5A6370")
const COLOR_FLOOR := Color("#20263A")
const COLOR_LOW_O2 := HudStyle.COLOR_AIR
const FIRE_COLORS := [Color("#D85A30"), Color("#EF9F27"), Color("#FDE6BF")]
## Ab dieser Dauer zählt ein Antippen als Gedrückthalten.
const LONG_PRESS_MS := 400

@export var hostile := false
## Sensorstufe des Spielers (nur für das Gegnerschiff wichtig).
var sensor_level := 3

var state: ShipState
var selected: CrewMember
var focused_room := -1
## Zuletzt losgeschickte Figur, für die Statuszeile.
var last_order: CrewMember
## Gegnerschiff: Waffen des Spielers (für die Fadenkreuze) und gerade gewählte Waffe.
var aim_weapons: Array[Weapon] = []
## Ladebalken des Sprungantriebs unter dem Schiff (Gegner auf der Flucht).
var show_jump := false
var aim_selected := -1
## Teleporter-Auswahl: Antippen einer Figur meldet crew_picked; `marked` bekommt einen blauen Rahmen.
var pick_mode := false
var marked: Array = []
## Gegnerschiff: die eigenen Leute drüben (ShipState.away des Spielers).
var own_away: Array = []

var _press_pos := Vector2.ZERO
var _press_time := 0
## Nur ein Loslassen zählt, dessen Drücken auch hier ankam. Sonst löst das Loslassen nach einer
## Dialog-Option (der Dialog ist dann schon zu) einen Tipp an alter Stelle aus, etwa an der Schleuse.
var _pressed := false
var _ship_texture: Texture2D
var _crew_sprites := {}  # CrewMember -> Sprite2D
var _time := 0.0
var _target_anim := {}  # Waffenindex -> 1..0 (Fadenkreuz zieht sich zusammen)
var _room_flash := {}  # Raumindex -> verbleibende Sekunden
var _shield_flash := 0.0
var _ghost_hull := 0.0
var _order_room := -1
var _order_time := 0.0
## Vorwarnung vor einem Enterkommando: Raum blinkt rot.
var _warn_room := -1
var _warn_time := 0.0
var _warn_color := COLOR_DAMAGE
const COLOR_BOT := Color(0.72, 0.86, 1.0)
const COLOR_WALL := Color("#0A0B16")
## Ebene über den Figuren für die Reparatur-Restzeit.
var _overlay: Node2D


## Kann mehrfach aufgerufen werden (neuer Gegner im selben Bildschirm).
func setup(p_state: ShipState) -> void:
	for sprite: Sprite2D in _crew_sprites.values():
		sprite.queue_free()
	_crew_sprites.clear()
	selected = null
	focused_room = -1
	last_order = null
	_order_room = -1
	_order_time = 0.0
	_target_anim.clear()
	_room_flash.clear()
	_warn_room = -1
	_warn_time = 0.0
	modulate = Color.WHITE
	state = p_state
	_ship_texture = load(state.layout.sprite_path)
	_ghost_hull = state.hull
	if _overlay == null:
		_overlay = Node2D.new()
		_overlay.z_index = 1
		_overlay.draw.connect(_draw_overlay)
		add_child(_overlay)
	_sync_crew()


func _add_sprite(member: CrewMember) -> void:
	var sprite := Sprite2D.new()
	CrewArt.setup_sprite(sprite, CrewArt.sheet_of(member.species, member.gender, member.look))
	if state.bots.has(member):
		sprite.modulate = COLOR_BOT
	elif hostile != state.intruders.has(member):  # Gegner-Crew und Enterer rötlich
		sprite.modulate = Color(1.0, 0.82, 0.78)
	add_child(sprite)
	_crew_sprites[member] = sprite


func get_size() -> Vector2:
	return _ship_texture.get_size() if _ship_texture else Vector2.ZERO


func select(member: CrewMember) -> void:
	_set_selection(member, -1)


func on_target_changed(weapon_idx: int) -> void:
	_target_anim[weapon_idx] = 1.0


func flash_room(room: int) -> void:
	_room_flash[room] = 0.35


## Vorwarnung: Raum blinkt `seconds` lang, rot (Enterkommando im Anflug) oder in `color`
## (z. B. COLOR_LOW_O2: dort erstickt jemand).
func warn_room(room: int, seconds: float, color := COLOR_DAMAGE) -> void:
	_warn_room = room
	_warn_time = seconds
	_warn_color = color


func flash_shield() -> void:
	_shield_flash = 1.0


func room_center(room: int) -> Vector2:
	return state.layout.room_rect(room).get_center()


func mount_point() -> Vector2:
	var m: Array = state.layout.stats.get("weapon_mount", [0, 0])
	return Vector2(m[0], m[1])


## Schildblase als [Mittelpunkt, Radien] in lokalen Koordinaten.
func shield_ellipse() -> Array:
	var e: Array = state.layout.stats.get("shield_ellipse", [0, 0, 1, 1])
	return [Vector2(e[0], e[1]), Vector2(e[2], e[3])]


func _process(delta: float) -> void:
	if not state:
		return
	_time += delta
	for k in _target_anim.keys():
		_target_anim[k] = maxf(_target_anim[k] - delta * 4.0, 0.0)
	_shield_flash = maxf(_shield_flash - delta * 3.0, 0.0)
	_order_time = maxf(_order_time - delta, 0.0)
	_warn_time = maxf(_warn_time - delta, 0.0)
	_ghost_hull = move_toward(_ghost_hull, state.hull, delta * 4.0) if _ghost_hull > state.hull else float(state.hull)
	for room in _room_flash.keys():
		_room_flash[room] -= delta
		if _room_flash[room] <= 0.0:
			_room_flash.erase(room)
	_sync_crew()
	queue_redraw()
	if _overlay:
		_overlay.queue_redraw()


func _sync_crew() -> void:
	for member in state.crew + state.intruders + state.bots:
		if not _crew_sprites.has(member):
			_add_sprite(member)
	for member: CrewMember in _crew_sprites.keys():
		var sprite: Sprite2D = _crew_sprites[member]
		if not state.crew.has(member) and not state.intruders.has(member) and not state.bots.has(member):
			# Gestorben: kurz rot aufleuchten, dann ausblenden; weggebeamt: blau
			_crew_sprites.erase(member)
			var c := Color(1, 0.3, 0.3) if member.hp <= 0.0 or state.bots.has(member) else Color(0.6, 0.85, 1.0)
			var tween := create_tween()
			tween.tween_property(sprite, "modulate", Color(c, 1), 0.1)
			tween.tween_property(sprite, "modulate", Color(c, 0), 0.6)
			tween.tween_callback(sprite.queue_free)
			if member == selected:
				_set_selection(null, -1)
			if member == last_order:
				last_order = null
			continue
		sprite.visible = can_see_crew() or state.intruders.has(member) or state.bots.has(member)
		sprite.position = state.layout.tile_center(member.tile_position()).round()
		# Pose: Gehen (Arme und Füße schwingen), Arbeiten (Hände am Gerät), Kämpfen (Schläge)
		sprite.frame = CrewArt.frame_of(sprite, member, _time)
		if member.is_moving() and int(floor((member.step_progress) * 2.0)) % 2 == 1:
			sprite.position.y -= 1.0  # leichtes Wippen beim Gehen
		match member.activity:
			"loeschen":
				sprite.position.x += -1.0 if fmod(_time * 10.0, 1.0) < 0.5 else 0.0
			"kaempfen", "aufbrechen", "sabotieren":
				if fmod(_time * 5.0, 1.0) < 0.25:
					sprite.position += Vector2(member.facing)


func _draw() -> void:
	if not state:
		return
	var layout := state.layout
	_draw_engines()
	draw_texture(_ship_texture, Vector2.ZERO, Color(state.layout.stats.get("tint", "#ffffff")))
	_draw_extra_walls()
	if hostile:
		_draw_room_info()
	else:
		_draw_installed_rooms()
	_draw_doors()
	_draw_airlocks()
	_draw_damage()
	_draw_oxygen()  # nach dem Schaden: Schraffur bleibt über dem roten Raum sichtbar
	_draw_breaches()
	_draw_fires()
	if _warn_time > 0.0 and _warn_room >= 0 and fmod(_warn_time * 4.0, 1.0) < 0.6:
		var wr := layout.room_rect(_warn_room).grow(-1)
		draw_rect(wr, Color(_warn_color, 0.35), true)
		draw_rect(wr, _warn_color, false, 1.0)
	if show_jump:
		_draw_jump_bar()
	if focused_room >= 0 and not (focused_room == _order_room and _order_time > 0.0):
		var rect := layout.room_rect(focused_room).grow(-1)
		draw_rect(rect, COLOR_ROOM, true)
		draw_rect(rect, COLOR_ROOM_EDGE, false, 1.0)
	if not hostile:
		_draw_order_rooms()
	# Konsolen: kleine Leiste an der Kachel, grün wenn besetzt
	for room in layout.rooms.size():
		var console: Variant = layout.console_of(room)
		if console == null or not can_see_rooms():
			continue
		var color := COLOR_CONSOLE_MANNED if state.operator_of(room) and can_see_crew() else COLOR_CONSOLE_FREE
		var top_left := layout.tile_center(Vector2(console)) - Vector2(7, 7)
		draw_rect(Rect2(top_left + Vector2(4, 1), Vector2(6, 2)), color)
	# Ziele aller laufenden Figuren
	for member in state.crew:
		if member.is_moving() and not hostile:
			var color := COLOR_TARGET if member == selected else Color(COLOR_TARGET, 0.45)
			_draw_tile_frame(layout.tile_center(Vector2(member.destination())), color, true)
	for member: CrewMember in marked:
		if state.crew.has(member):
			_draw_tile_frame(layout.tile_center(member.tile_position()).round(), COLOR_BEAM, false)
	if hostile:
		for member: CrewMember in own_away:
			if state.intruders.has(member) and member != selected:
				_draw_tile_frame(layout.tile_center(member.tile_position()).round(), Color(COLOR_BEAM, 0.6), true)
	if selected:
		_draw_tile_frame(layout.tile_center(selected.tile_position()).round(), COLOR_SELECTED, false)
		if hostile and selected.is_moving():
			_draw_tile_frame(layout.tile_center(Vector2(selected.destination())), COLOR_TARGET, true)
	if hostile:
		_draw_aims()
	_draw_crew_health()
	_draw_shield()
	if hostile:
		_draw_hull_bar()


## Wände nachträglich geteilter Räume (`wall` im Schiffs-JSON), die das Sprite nicht zeigt.
func _draw_extra_walls() -> void:
	for room in state.layout.rooms.size():
		if state.layout.rooms[room].get("wall", false):
			draw_rect(state.layout.room_rect(room), COLOR_WALL, false, 2.0)


## Eigenes Schiff: nachträglich eingebaute Module (Batterie, Teleporter, Droiden-Bay) überdecken das
## „+“ des Erweiterungsraums.
func _draw_installed_rooms() -> void:
	var layout := state.layout
	for room in layout.rooms.size():
		var system: String = layout.rooms[room].system
		if not ShipState.MODULES.has(system):
			continue
		var rect := layout.room_rect(room)
		var t := layout.tile_size
		for tx in int(rect.size.x / t):
			for ty in int(rect.size.y / t):
				var c := Color("#2B3249") if (tx + ty) % 2 == 0 else Color("#20263A")
				draw_rect(Rect2(rect.position + Vector2(tx * t, ty * t), Vector2(t, t)), c)
		SystemIcons.draw(self, rect.get_center(), system)


func can_see_rooms() -> bool:
	return not hostile or Sensors.shows_rooms(sensor_level)


func can_see_crew() -> bool:
	return not hostile or Sensors.shows_crew(sensor_level)


## Sieht man, was in diesem Raum passiert (Reparatur, Löschen, Tote)? Eigenes Schiff immer;
## Gegnerschiff ab Sensorstufe 2 oder wenn eigene Leute drüben im Raum stehen.
func sees_inside(room: int) -> bool:
	if can_see_crew():
		return true
	for member: CrewMember in own_away:
		if state.intruders.has(member) and state.layout.room_index_at(member.current_tile()) == room:
			return true
	return false


func can_see_power() -> bool:
	return not hostile or Sensors.shows_power(sensor_level)


## Gegnerschiff: Raumsymbole (ab Sensorstufe 1) und Energiebalken je System (ab Stufe 3).
## Ohne Sensoren nur ein Fragezeichen je Raum.
func _draw_room_info() -> void:
	var layout := state.layout
	var font := ThemeDB.fallback_font
	for room in layout.rooms.size():
		var rect := layout.room_rect(room)
		var system: String = layout.rooms[room].system
		if not can_see_rooms():
			draw_string(font, rect.get_center() + Vector2(-2, 3), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.25))
			continue
		SystemIcons.draw(self, rect.get_center(), system)
		var sys: ShipSystem = state.systems.get(system)
		if not can_see_power() or sys == null or system in ["reaktor", "cockpit"]:
			continue
		for b in sys.capacity:
			var color := Color("#5DCAA5") if b < sys.power else (COLOR_DAMAGE if b >= sys.usable() else Color("#2A2F3A"))
			draw_rect(Rect2(rect.position + Vector2(2 + b * 3, rect.size.y - 4), Vector2(2, 2)), color)
func _draw_engines() -> void:
	var level := state.level("antrieb")
	if level <= 0 or state.is_destroyed():
		return
	var dir := float(state.layout.stats.get("engine_dir", -1))
	var colors: Array = FLAME_ENEMY if hostile else FLAME_PLAYER
	var tick := int(_time * 18.0)
	var i := 0
	for e: Array in state.layout.stats.get("engines", []):
		i += 1
		var flicker := float((tick * 7 + i * 13) % 5) * 0.5
		# Ladender Sprungantrieb: Flammen werden länger und heller
		var length := roundf(3.0 + level * 3.0 + flicker + state.jump_charge * 6.0)
		var p := Vector2(e[0], e[1])
		var outer := Rect2(p + Vector2(0 if dir > 0 else -length, -2), Vector2(length, 4))
		var core_len := roundf(length * 0.55)
		var core := Rect2(p + Vector2(0 if dir > 0 else -core_len, -1), Vector2(core_len, 2))
		draw_rect(outer, Color(colors[0], 0.75))
		draw_rect(core, colors[1])


## Fluchtanzeige: Ladebalken unter dem Schiff mit blinkendem Rahmen. Lädt er nicht (Antrieb ohne
## Energie, Cockpit leer), bleibt der Balken grau.
func _draw_jump_bar() -> void:
	var w := 44.0
	var rect := Rect2(Vector2(roundf((get_size().x - w) / 2.0), get_size().y + 2.0), Vector2(w, 4))
	var charging := state.can_charge_jump()
	var color := HudStyle.COLOR_WARN if charging else HudStyle.COLOR_DIM
	draw_rect(rect.grow(1), Color("#0A0B16", 0.9))
	draw_rect(rect, HudStyle.COLOR_OFF)
	draw_rect(Rect2(rect.position, Vector2(roundf(w * state.jump_charge), rect.size.y)), color)
	if charging and fmod(_time, 0.6) < 0.3:
		draw_rect(rect.grow(1), HudStyle.COLOR_BAD, false, 1.0)


## Luftschleusen: Luke mit gelbem Warnstreifen; offen schwarz mit rot blinkendem Rand.
func _draw_airlocks() -> void:
	var layout := state.layout
	for i in layout.airlocks.size():
		var lock: Dictionary = layout.airlocks[i]
		var edge := airlock_point(i)
		var dir: Vector2 = Vector2(lock.dir)
		var along := Vector2(absf(dir.y), absf(dir.x))  # entlang der Wand
		var size := along * 7.0 + Vector2(absf(dir.x), absf(dir.y)) * 3.0
		var rect := Rect2((edge - size / 2.0).round(), size)
		var stripe := along * 5.0 + Vector2(absf(dir.x), absf(dir.y))
		if state.airlock_open[i]:
			draw_rect(rect, Color("#07080F"))
			var blink := 1.0 if fmod(_time, 0.5) < 0.25 else 0.4
			draw_rect(rect, Color(COLOR_DAMAGE, blink), false, 1.0)
		else:
			draw_rect(rect, Color("#2A2F3A"))
			draw_rect(rect, Color("#0A0B16"), false, 1.0)
			draw_rect(Rect2((edge - stripe / 2.0).round(), stripe), Color("#FAC775"))


## Mitte der Luke auf der Außenwand.
func airlock_point(i: int) -> Vector2:
	var lock: Dictionary = state.layout.airlocks[i]
	var dir: Vector2 = Vector2(lock.dir)
	return state.layout.tile_center(Vector2(lock.tile)) + dir * (state.layout.tile_size / 2.0)


func door_point(pair: Array) -> Vector2:
	return (state.layout.tile_center(Vector2(pair[0])) + state.layout.tile_center(Vector2(pair[1]))) / 2.0


## Türen: zu = helle Platte, offen = Durchgang mit eingefahrenen Flügeln.
func _draw_doors() -> void:
	for pair: Array in state.layout.door_list():
		var c := door_point(pair)
		var vertical: bool = pair[0].x != pair[1].x  # Wand senkrecht
		var size := Vector2(2, 6) if vertical else Vector2(6, 2)
		var rect := Rect2((c - size / 2.0).round(), size)
		if state.is_door_open(pair[0], pair[1]):
			draw_rect(rect, COLOR_FLOOR)
			var stub := Vector2(2, 1) if vertical else Vector2(1, 2)
			draw_rect(Rect2(rect.position, stub), COLOR_DOOR_EDGE)
			draw_rect(Rect2(rect.end - stub, stub), COLOR_DOOR_EDGE)
		else:
			draw_rect(rect, COLOR_DOOR)
			var mid := Rect2(rect.position + (Vector2(0, 2) if vertical else Vector2(2, 0)), Vector2(2, 2))
			draw_rect(mid, COLOR_DOOR_EDGE)


## Wenig Sauerstoff: violetter Schleier mit schrägen Streifen (Schaden ist rot und flächig mit
## Rahmen, so bleibt beides unterscheidbar, auch zusammen). Unter O2_LOW (Crew erstickt) wandern
## die Streifen, oben rechts blinkt „O2“.
func _draw_oxygen() -> void:
	for room in state.layout.rooms.size():
		var o: float = state.oxygen[room]
		if o >= 0.75:
			continue
		var rect := state.layout.room_rect(room).grow(-2)  # roter Schadensrahmen (grow −1) bleibt frei
		var lack := (0.75 - o) / 0.75
		draw_rect(rect, Color(COLOR_LOW_O2, 0.08 + 0.12 * lack))
		var critical := o < ShipState.O2_LOW
		var shift := fmod(_time * 6.0, 5.0) if critical else 0.0
		_hatch(rect, Color(COLOR_LOW_O2, 0.25 + 0.5 * lack), 5.0, shift)
		if critical and fmod(_time, 0.8) < 0.55:
			var label := "O2"
			var w := HudStyle.text_width(label)
			var p := Vector2(rect.end.x - w - 2.0, rect.position.y + 1.0)
			draw_rect(Rect2(p - Vector2(1, 0), Vector2(w + 2, 8)), Color("#07080F", 0.85))
			HudStyle.text(self, p + Vector2(0, 7), label, COLOR_LOW_O2)


## Schräge Streifen „/“ (x + y = konstant) im Abstand `gap`, auf `rect` beschnitten. Andersherum
## als die grauen Streifen leerer Erweiterungsräume in der Schiffsgrafik.
func _hatch(rect: Rect2, color: Color, gap: float, shift := 0.0) -> void:
	var c := rect.position.x + rect.position.y + fmod(shift, gap)
	while c < rect.end.x + rect.end.y:
		var top := maxf(rect.position.y, c - rect.end.x)
		var bottom := minf(rect.end.y, c - rect.position.x)
		if bottom > top:
			draw_line(Vector2(c - top, top), Vector2(c - bottom, bottom), color, 1.0)
		c += gap


## Hüllenbruch: dunkles Loch mit hellem Rand.
func _draw_breaches() -> void:
	for t: Vector2i in state.breaches:
		var c := state.layout.tile_center(Vector2(t)).round()
		draw_rect(Rect2(c + Vector2(-3, -2), Vector2(6, 4)), Color("#8E97A4"))
		draw_rect(Rect2(c + Vector2(-2, -3), Vector2(4, 6)), Color("#8E97A4"))
		draw_rect(Rect2(c + Vector2(-2, -1), Vector2(4, 2)), Color("#07080F"))
		draw_rect(Rect2(c + Vector2(-1, -2), Vector2(2, 4)), Color("#07080F"))


## Feuer: drei flackernde Flammenzungen je Kachel, Größe nach Stärke.
func _draw_fires() -> void:
	for t: Vector2i in state.fires:
		var strength: float = state.fires[t]
		# Ohne Blick ins Gegnerschiff sieht man nur, dass es brennt, nicht ob gelöscht wird
		if not sees_inside(state.layout.room_index_at(t)):
			strength = 0.7
		var c := state.layout.tile_center(Vector2(t)).round()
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


## Über den Figuren: Tätigkeitssymbol und (wenn verletzt) ein kleiner Lebensbalken.
func _draw_crew_health() -> void:
	if not can_see_crew():
		return
	for member in state.crew + state.intruders + state.bots:
		var head := state.layout.tile_center(member.tile_position()).round()
		if member.activity != "":
			ActivityIcons.draw(self, head + Vector2(-3, -18 + (1 if fmod(_time * 2.0, 1.0) < 0.5 else 0)), member.activity)
		if member.is_captain() and not hostile:
			HudStyle.star(self, head + Vector2(3, -9))
		if member.hp >= member.max_hp:
			continue
		var p := head + Vector2(-5, -10)
		var ratio := member.hp / member.max_hp
		var color := Color("#5DCAA5") if ratio > 0.6 else (Color("#FAC775") if ratio > 0.3 else COLOR_DAMAGE)
		if state.crew.has(member) and state.is_suffocating(member):
			color = COLOR_LOW_O2 if fmod(_time, 0.5) < 0.3 else COLOR_LOW_O2.lightened(0.4)  # erstickt
		draw_rect(Rect2(p, Vector2(10, 2)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(p, Vector2(roundf(10 * ratio), 2)), color)


## Beschädigte Systeme: rot pulsierender Raum, gelber Balken für den Reparaturfortschritt.
## Frisch getroffene Räume blitzen kurz auf.
func _draw_damage() -> void:
	var layout := state.layout
	for room in layout.rooms.size():
		var rect := layout.room_rect(room).grow(-1)
		var sys: ShipSystem = state.systems.get(layout.rooms[room].system)
		if sys and sys.damage > 0:
			var pulse := 0.16 + 0.10 * sin(_time * 6.0)
			if sys.usable() <= 0:
				pulse += 0.08
			draw_rect(rect, Color(COLOR_DAMAGE, pulse))
			draw_rect(rect, Color(COLOR_DAMAGE, 0.7), false, 1.0)
			if sys.repair_progress > 0.0 and sees_inside(room):
				var bar := Rect2(rect.position + Vector2(3, rect.size.y - 4), Vector2(rect.size.x - 6, 2))
				draw_rect(bar, Color(0, 0, 0, 0.7))
				draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * sys.repair_progress), 2)), COLOR_REPAIR)

		if _room_flash.has(room):
			var t: float = _room_flash[room] / 0.35
			draw_rect(rect, Color(1, 1, 1, 0.55 * t) if t > 0.6 else Color(COLOR_DAMAGE, 0.5 * t))


## Eigenes Schiff, über der Crew (eigene Ebene): Restzeit fürs Reparieren je Raum. Grün, wenn die
## Crew schneller arbeitet als ein Mensch ohne Erfahrung (Spezies, Erfahrung, mehrere Leute).
## Die Restzeit der Schilde steht in der Statusanzeige (StatusBar).
func _draw_overlay() -> void:
	if not state or hostile:
		return
	var layout := state.layout
	for room in layout.rooms.size():
		var sys: ShipSystem = state.systems.get(layout.rooms[room].system)
		if sys == null or sys.damage <= 0 or sys.repair_progress <= 0.0:
			continue
		var left := state.repair_seconds_left(sys.id)
		if left == INF:
			continue
		var rate: float = state.repair_rates.get(sys.id, 0.0)
		var rect := layout.room_rect(room).grow(-1)
		var label := HudStyle.seconds(left)
		var w := HudStyle.text_width(label)
		var pos := Vector2(roundf(rect.get_center().x - w / 2.0), rect.end.y - 6)
		_overlay.draw_rect(Rect2(pos + Vector2(-1, -7), Vector2(w + 2, 8)), Color(0, 0, 0, 0.7))
		_overlay_text(pos, label, COLOR_ORDER if rate > 1.001 else COLOR_REPAIR)


func _overlay_text(pos: Vector2, label: String, color: Color) -> void:
	HudStyle.text(_overlay, pos + Vector2(1, 1), label, Color(0, 0, 0, 0.85))
	HudStyle.text(_overlay, pos, label, color)


## Fadenkreuze der eigenen Waffen: Ecken um den Zielraum, daneben die Waffennummern.
## Beim Anvisieren ziehen sich die Ecken zusammen; die gerade gewählte Waffe blinkt.
func _draw_aims() -> void:
	var by_room := {}  # Raum -> [Waffenindex]
	for i in aim_weapons.size():
		var room := aim_weapons[i].target
		if room >= 0:
			if not by_room.has(room):
				by_room[room] = []
			by_room[room].append(i)
	var font := ThemeDB.fallback_font
	for room: int in by_room:
		var anim := 0.0
		var highlighted := false
		for i: int in by_room[room]:
			anim = maxf(anim, _target_anim.get(i, 0.0))
			highlighted = highlighted or i == aim_selected
		var rect := state.layout.room_rect(room).grow(1.0 + roundf(anim * 6.0))
		var alpha := 0.75 + 0.25 * sin(_time * 8.0)
		if highlighted:
			alpha = 1.0 if fmod(_time, 0.4) < 0.2 else 0.35
		var color := Color(COLOR_AIM, alpha)
		var p := rect.position
		var s := rect.size
		var l := 5.0
		for c: Vector2 in [p, p + Vector2(s.x, 0), p + Vector2(0, s.y), p + s]:
			var dx := 1.0 if c.x == p.x else -1.0
			var dy := 1.0 if c.y == p.y else -1.0
			draw_rect(Rect2(c.x if dx > 0 else c.x - l, c.y if dy > 0 else c.y - 1, l, 1), color)
			draw_rect(Rect2(c.x if dx > 0 else c.x - 1, c.y if dy > 0 else c.y - l, 1, l), color)
		var labels := PackedStringArray()
		for i: int in by_room[room]:
			labels.append(str(i + 1))
		var text := " ".join(labels)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		var box := Rect2(p + Vector2(-1, -9), Vector2(w + 4, 8))
		draw_rect(box, Color(COLOR_AIM, 0.85))
		draw_string(font, box.position + Vector2(2, 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)


## Schildblase: schimmernde Ellipse je nach Schichtzahl, Aufladen als wachsender Bogen.
func _draw_shield() -> void:
	var e := shield_ellipse()
	var center: Vector2 = e[0]
	var radius: Vector2 = e[1]
	var layers := state.shield_layers
	var pts := PackedVector2Array()
	for i in SHIELD_SEGMENTS + 1:
		var a := TAU * i / SHIELD_SEGMENTS
		pts.append(center + Vector2(cos(a) * radius.x, sin(a) * radius.y))
	if layers > 0 or _shield_flash > 0.0:
		var fill := Color(COLOR_SHIELD, 0.05 * layers + 0.18 * _shield_flash)
		draw_colored_polygon(pts.slice(0, SHIELD_SEGMENTS), fill)
		for i in SHIELD_SEGMENTS:
			var alpha := 0.25 + 0.2 * sin(i * 0.9 - _time * 3.0) + 0.12 * layers + 0.6 * _shield_flash
			var color := COLOR_SHIELD_CORE if _shield_flash > 0.5 else COLOR_SHIELD
			draw_line(pts[i], pts[i + 1], Color(color, clampf(alpha, 0.0, 1.0)), 1.0)
	if layers < state.max_shield_layers() and state.shield_progress > 0.0:
		var n := int(SHIELD_SEGMENTS * state.shield_progress)
		for i in n:
			draw_line(pts[i], pts[i + 1], Color(COLOR_SHIELD, 0.3), 1.0)



## Gegner: Hülle als Zahl und Balken über dem Schiff, darunter getrennt die Schildschichten.
## Frisch verlorene Punkte glühen kurz rot nach (nie weiß, damit es nicht nach Heilung aussieht).
func _draw_hull_bar() -> void:
	var font := ThemeDB.fallback_font
	var ratio := float(state.hull) / maxf(state.max_hull, 1)
	var color := Color("#5DCAA5") if ratio > 0.5 else (Color("#FAC775") if ratio > 0.25 else COLOR_DAMAGE)
	var label := "%d/%d" % [state.hull, state.max_hull]
	var text_pos := Vector2(4, -9)
	var title: String = Loc.t(state.layout.display_name)
	draw_string(font, Vector2(5, -19), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(4, -20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#F7C1C1"))
	draw_string(font, text_pos + Vector2(1, 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0, 0, 0, 0.8))
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)
	var origin := Vector2(6 + font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x, -15)
	for i in state.max_hull:
		var rect := Rect2(origin + Vector2(i * 3, 0), Vector2(2, 5))
		if i < state.hull:
			draw_rect(rect, color)
		elif i < ceili(_ghost_hull):
			draw_rect(rect, Color(COLOR_DAMAGE, 0.5 + 0.5 * sin(_time * 20.0)))
		else:
			draw_rect(rect, Color("#2A2F3A"))
	for i in state.max_shield_layers():
		var p := origin + Vector2(i * 7, 7)
		draw_rect(Rect2(p, Vector2(5, 3)), COLOR_SHIELD if i < state.shield_layers else Color("#2A2F3A"))
		if i == state.shield_layers and state.shield_progress > 0.0:
			draw_rect(Rect2(p, Vector2(roundf(5 * state.shield_progress), 3)), Color(COLOR_SHIELD, 0.4))


## Bestätigung für Laufbefehle: Zielräume laufender Figuren grün umrandet.
## Der zuletzt befohlene Raum blinkt kurz kräftig und ist leicht grün gefüllt.
func _draw_order_rooms() -> void:
	var layout := state.layout
	var rooms := {}
	for member in state.crew:
		if member.is_moving():
			rooms[layout.room_index_at(member.destination())] = true
	if _order_time > 0.0:
		rooms[_order_room] = true
	for room: int in rooms:
		if room < 0:
			continue
		var rect := layout.room_rect(room).grow(-1)
		var alpha := 0.5
		if room == _order_room and _order_time > 0.0:
			alpha = 1.0 if fmod(_order_time * 4.0, 1.0) < 0.6 else 0.55
			draw_rect(rect, Color(COLOR_ORDER, 0.16 * alpha), true)
			draw_rect(rect.grow(1), Color(COLOR_ORDER, 0.5 * alpha), false, 1.0)
		draw_rect(rect, Color(COLOR_ORDER, alpha), false, 1.0)


## Rahmen um eine Kachel; `corners_only` zeichnet nur die Ecken (Ziel-Markierung).
func _draw_tile_frame(center: Vector2, color: Color, corners_only: bool) -> void:
	var half := state.layout.tile_size / 2.0
	var rect := Rect2(center - Vector2(half, half), Vector2(half, half) * 2)
	if not corners_only:
		draw_rect(rect, color, false, 1.0)
		return
	var p := rect.position
	var s := rect.size
	for corner in [p, p + Vector2(s.x - 3, 0), p + Vector2(0, s.y - 1), p + Vector2(s.x - 3, s.y - 1)]:
		draw_rect(Rect2(corner, Vector2(3, 1)), color)
	for corner in [p, p + Vector2(0, s.y - 3), p + Vector2(s.x - 1, 0), p + Vector2(s.x - 1, s.y - 3)]:
		draw_rect(Rect2(corner, Vector2(1, 3)), color)


func _unhandled_input(event: InputEvent) -> void:
	if not state or not visible or not (event is InputEventMouseButton):
		return
	if hostile:
		_hostile_input(event)
		return
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		_set_selection(null, -1)
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_press_pos = make_input_local(event).position
		_press_time = Time.get_ticks_msec()
		_pressed = true
	elif _pressed:
		_pressed = false
		tap(_press_pos, Time.get_ticks_msec() - _press_time >= LONG_PRESS_MS)
	get_viewport().set_input_as_handled()


## Gegnerschiff: nur Antippen innerhalb des Sprites gehört hierher.
func _hostile_input(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var local: Vector2 = (make_input_local(event) as InputEventMouseButton).position
	if not Rect2(Vector2.ZERO, get_size()).has_point(local):
		return
	get_viewport().set_input_as_handled()
	if event.pressed:
		_pressed = true
		return
	if not _pressed:
		return
	_pressed = false
	var layout := state.layout
	var in_tiles := (local - Vector2(layout.grid_origin)) / layout.tile_size - Vector2(0.5, 0.5)
	var mine := _away_near(in_tiles)
	if mine:
		_set_selection(null if mine == selected else mine, -1)
		away_selected.emit(selected)
		return
	var room := state.layout.room_index_at(state.layout.local_to_tile(local))
	if room < 0:
		# Knapp daneben: nächsten Raum nehmen, damit der Daumen nicht genau treffen muss
		var best := INF
		for i in state.layout.rooms.size():
			var d := room_center(i).distance_to(local)
			if d < best and d < 24.0:
				best = d
				room = i
	if room >= 0:
		room_tapped.emit(room)


## Eigene Person drüben in der Nähe einer Position (in Kacheln) oder null.
func _away_near(pos: Vector2) -> CrewMember:
	var best: CrewMember = null
	var best_dist := HIT_RADIUS
	for member: CrewMember in own_away:
		if not state.intruders.has(member):
			continue
		var dist := member.tile_position().distance_to(pos)
		if dist <= best_dist:
			best = member
			best_dist = dist
	return best


## Antippen an einer Position relativ zum Schiff. Andere Eingabearten
## (Controller, Tastatur) können später ebenfalls hierüber gehen.
func tap(local_pos: Vector2, long_press := false) -> void:
	var layout := state.layout
	var tile := layout.local_to_tile(local_pos)
	var room := layout.room_index_at(tile)
	var in_tiles := (local_pos - Vector2(layout.grid_origin)) / layout.tile_size - Vector2(0.5, 0.5)
	var near := state.crew_near(in_tiles, HIT_RADIUS)
	if pick_mode and near:
		crew_picked.emit(near)
		return

	if selected and long_press and room >= 0 and near != selected:
		if state.order_move_to_tile(selected, tile, true):
			_finish_order(room)
			return
	if near:
		_set_selection(null if near == selected else near, -1)
		return
	# Mit ausgewählter Figur gilt ein Tipp in einen Raum als Laufbefehl, auch an der Außenwand:
	# Schleusen öffnen sich dann nicht aus Versehen.
	if _toggle_hatch(local_pos, selected == null or room < 0):
		return
	if selected and room >= 0:
		# Kachel nur reserviert (jemand ist unterwegs dorthin): freie Kachel im Raum nehmen
		if state.order_move_to_tile(selected, tile, false) or state.order_move(selected, room):
			_finish_order(room)
		return
	_set_selection(null, room)


## Tür oder Luftschleuse in der Nähe umschalten. Wahr, wenn etwas getroffen wurde.
func _toggle_hatch(local_pos: Vector2, airlocks := true) -> bool:
	for i in state.layout.airlocks.size():
		if airlocks and airlock_point(i).distance_to(local_pos) <= AIRLOCK_HIT:
			hatch_toggled.emit("airlock", state.toggle_airlock(i))
			return true
	var best: Array = []
	var best_dist := DOOR_HIT
	for pair: Array in state.layout.door_list():
		var d := door_point(pair).distance_to(local_pos)
		if d <= best_dist:
			best = pair
			best_dist = d
	if not best.is_empty():
		hatch_toggled.emit("door", state.toggle_door(best[0], best[1]))
		return true
	return false


func _finish_order(room: int) -> void:
	Sfx.play("crew_order")
	last_order = selected
	_order_room = room
	_order_time = ORDER_FLASH
	_set_selection(null, room)


func _set_selection(member: CrewMember, room_idx: int) -> void:
	selected = member
	focused_room = room_idx
	queue_redraw()
	selection_changed.emit(member, room_idx)
