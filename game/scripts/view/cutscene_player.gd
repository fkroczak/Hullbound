class_name CutscenePlayer
extends Control
## Zwischensequenzen (data/cutscenes.json, Cutscenes): oben und unten schwarze Balken, dazwischen
## eine gezeichnete Pixelszene (vorhandene Schiffs- und Crew-Grafiken, sonst Formen in den
## Farben der festen Palette), unten Sprecher und Text, der sich wie auf einer Schreibmaschine
## aufbaut. Antippen (oder Leertaste/Enter) zeigt den Text ganz, dann die nächste Zeile; nach der
## letzten Zeile eines Bilds kommt das nächste. ÜBERSPRINGEN (oder Escape) beendet alle wartenden
## Sequenzen. Solange eine läuft, steht das Spiel (ship_screen.gd fragt `visible`).
##
## Stimmen der Gefalteten (Jägerflotte, Flaggschiff, Gefalteter) stehen violett mit flackerndem
## Doppelbild, der eigene Captain grün, alle anderen orange, der Erzähler ohne Namen.

signal finished

## Gezeichnete Szenen (art in data/cutscenes.json).
const ART := ["planet_abflug", "kristall", "jaeger", "sprung", "echos", "faltung", "funk", "station", "tor",
	"wrack", "flaggschiff_fall", "saal", "gefalteter"]
const CHARS_PER_SEC := 45.0
const FADE := 0.45
const BAR := 16.0
const TEXT_H := 52.0
const LINE_H := 10.0
## Stimmen aus gefalteten Welten (violett, flackernd).
const FOLDED_VOICES := ["Jägerflotte", "Flaggschiff", "Gefalteter"]

const COLOR_BLACK := Color("#000000")
const COLOR_TITLE := Color("#FDE6BF")
const COLOR_OTHER := Color("#EF9F27")
const COLOR_OWN := Color("#5DCAA5")
const COLOR_FOLD := Color("#B57BEB")
const COLOR_FOLD_GHOST := Color("#9FE1CB")
const COLOR_STAR := Color("#747D8A")
const COLOR_STAR_HI := Color("#E6EAF0")

## Name für die eigenen Zeilen (@du): Vorname des Captains.
var captain := "Mara"
## Außenhülle des eigenen Schiffs.
var player_ship := "res://assets/ships/mensch_frachter_aussen.png"

var _queue: Array[String] = []
var _scene: Dictionary = {}
var _shot := 0
var _line := 0
var _chars := 0.0
var _time := 0.0  # seit Beginn des Bilds
var _clock := 0.0
var _skip_rect := Rect2()
var _tex := {}  # Pfad -> Texture2D (oder null)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Sequenzen anstellen. Ohne `force` nur solche, die noch nie liefen (Lexikon: force = true).
## Liefert true, wenn danach etwas läuft.
func play(ids: Array, force := false) -> bool:
	for id: String in ids:
		var wanted := Cutscenes.exists(id) if force else Cutscenes.is_new(id)
		if wanted and not _queue.has(id) and str(_scene.get("id", "")) != id:
			_queue.append(id)
	if _scene.is_empty():
		_next_scene()
	return visible


func current_id() -> String:
	return str(_scene.get("id", ""))


func _next_scene() -> void:
	if _queue.is_empty():
		_scene = {}
		if visible:
			visible = false
			finished.emit()
		return
	var id: String = _queue.pop_front()
	_scene = Cutscenes.get_scene(id)
	Cutscenes.mark_seen(id)
	_shot = 0
	_start_shot()
	visible = true
	Sfx.play("dialog_open")


func _start_shot() -> void:
	_line = 0
	_chars = 0.0
	_time = 0.0


func _shot_data() -> Dictionary:
	return _scene.shots[_shot]


func _lines() -> Array:
	return _shot_data().get("lines", [])


func _text() -> String:
	return Loc.t(str(_lines()[_line][1]))


func _speaker_raw() -> String:
	return str(_lines()[_line][0])


func _speaker() -> String:
	var who := _speaker_raw()
	if who == "@du":
		return captain
	return Loc.t(who) if who != "" else ""


## Weiter: erst den Text ganz zeigen, dann die nächste Zeile, dann das nächste Bild.
func advance() -> void:
	if _scene.is_empty():
		return
	if _chars < _text().length():
		_chars = _text().length()
		return
	_line += 1
	_chars = 0.0
	if _line < _lines().size():
		return
	_shot += 1
	if _shot < (_scene.shots as Array).size():
		_start_shot()
	else:
		_next_scene()


## Alle wartenden Sequenzen beenden.
func skip() -> void:
	_queue.clear()
	_scene = {}
	if visible:
		visible = false
		finished.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_clock += delta
	_chars += delta * CHARS_PER_SEC
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	if _skip_rect.grow(2).has_point(event.position):
		Sfx.play("ui_click")
		skip()
	else:
		advance()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") or (event is InputEventKey and event.pressed and event.keycode == KEY_SPACE):
		advance()
		get_viewport().set_input_as_handled()


# --- Zeichnen ---


func _draw() -> void:
	if _scene.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BLACK)
	var stage := Rect2(0, BAR, size.x, size.y - BAR - TEXT_H - 6.0)
	_draw_art(stage, str(_shot_data().get("art", "")), _shot_data().get("params", {}))
	# Balken über allem, was aus der Bühne ragt
	draw_rect(Rect2(0, 0, size.x, BAR), COLOR_BLACK)
	draw_rect(Rect2(0, stage.end.y, size.x, size.y - stage.end.y), COLOR_BLACK)
	draw_line(Vector2(0, stage.position.y), Vector2(size.x, stage.position.y), Color("#363E58"), 1.0)
	draw_line(Vector2(0, stage.end.y), Vector2(size.x, stage.end.y), Color("#363E58"), 1.0)
	var fade := clampf(1.0 - _time / FADE, 0.0, 1.0)
	if fade > 0.0:
		draw_rect(stage, Color(0, 0, 0, fade))
	HudStyle.text(self, Vector2(8, 11), Loc.t(str(_scene.get("title", ""))).to_upper(), HudStyle.COLOR_GOLD)
	var label := Loc.t("ÜBERSPRINGEN")
	var w := HudStyle.text_width(label) + 12.0
	_skip_rect = Rect2(size.x - w - 4.0, 1.0, w, 14.0)
	HudStyle.button(self, _skip_rect, label, HudStyle.COLOR_DIM)
	_draw_text()


func _draw_text() -> void:
	var box := Rect2(8, size.y - TEXT_H - 3.0, size.x - 16, TEXT_H)
	HudStyle.box(self, box, HudStyle.COLOR_EDGE, Color("#0A0B16"))
	var x := box.position.x + 7
	var y := box.position.y + 12
	var who := _speaker()
	var folded := FOLDED_VOICES.has(_speaker_raw())
	var color := HudStyle.COLOR_TEXT
	if who != "":
		var who_color := COLOR_OWN if _speaker_raw() == "@du" else (COLOR_FOLD if folded else COLOR_OTHER)
		HudStyle.text(self, Vector2(x, y), who, who_color)
		y += 12
		if folded:
			color = Color("#D9CCF2")
	else:
		color = Color("#A9B0BB")
	var lines := HudStyle.wrap_text(_text(), box.size.x - 14)
	var left := int(_chars)
	for i in lines.size():
		if left <= 0:
			break
		var part := lines[i].substr(0, left)
		var pos := Vector2(x, y + i * LINE_H)
		if folded and fmod(_clock * 7.0 + i, 3.0) < 0.6:
			HudStyle.text(self, pos + Vector2(1, 0), part, Color(COLOR_FOLD_GHOST, 0.45))
		HudStyle.text(self, pos, part, color)
		left -= lines[i].length() + 1
	if _chars >= _text().length() and fmod(_clock, 0.9) < 0.6:
		var tip := box.end - Vector2(10, 7)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(5, 0), tip + Vector2(2.5, 3)]), HudStyle.COLOR_GOLD)


func _texture(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


## Außenhülle eines Schiffs aus data/ships (Sprite + „_aussen“).
func _ship_texture(ship_id: String) -> Texture2D:
	var direct := "res://assets/ships/%s_aussen.png" % ship_id
	if ResourceLoader.exists(direct):
		return _texture(direct)
	var path := "res://data/ships/%s.json" % ship_id
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			var sprite := str(data.get("sprite", ""))
			var outside := sprite.get_basename() + "_aussen.png"
			return _texture(outside if ResourceLoader.exists(outside) else sprite)
	return null


## Ganzzahlige Verkleinerung (1, 1/2, 1/4), damit die Pixel gleichmäßig bleiben.
static func fit_scale(tex_size: Vector2, box: Vector2) -> float:
	var s := 1.0
	while s > 0.25 and (tex_size.x * s > box.x or tex_size.y * s > box.y):
		s /= 2.0
	return s


## Textur mittig um `center`; `flip` spiegelt (Bug nach rechts), `rot` dreht um die Mitte.
func _sprite(tex: Texture2D, center: Vector2, scale: float, modulate := Color.WHITE, flip := false, rot := 0.0, region := Rect2()) -> void:
	if tex == null:
		return
	var src := region if region.has_area() else Rect2(Vector2.ZERO, tex.get_size())
	var dest := src.size * scale
	draw_set_transform(center.round(), rot, Vector2(-1 if flip else 1, 1))
	draw_texture_rect_region(tex, Rect2((-dest / 2.0).round(), dest), src, modulate)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _stars(r: Rect2, speed: float, count := 60, streak := 0.0) -> void:
	for i in count:
		var x0 := fmod(i * 73.13 + 11.0, r.size.x)
		var y := r.position.y + fmod(i * 41.71 + 5.0, r.size.y)
		var layer := 0.35 + 0.65 * float(i % 3) / 2.0
		var x := r.position.x + fposmod(x0 - _time * speed * layer, r.size.x)
		var color := COLOR_STAR_HI if i % 7 == 0 else Color(COLOR_STAR, 0.5 + 0.5 * layer)
		if streak > 0.0:
			draw_line(Vector2(x, y), Vector2(x + streak * layer, y), color, 1.0)
		else:
			draw_rect(Rect2(Vector2(x, y).floor(), Vector2.ONE), color)


## Ellipse als Umriss (Faltringe, Sprungtor).
func _ellipse(c: Vector2, rx: float, ry: float, color: Color, width := 1.0) -> void:
	var pts := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, color, width)


## Unregelmäßiger Herzschlag des Kristalls (0..1).
func _beat() -> float:
	var p := fmod(_time, 1.4)
	return maxf(exp(-p * 7.0), 0.6 * exp(-absf(p - 0.38) * 10.0))


func _draw_art(r: Rect2, art: String, params: Dictionary) -> void:
	var c := r.get_center()
	match art:
		"planet_abflug":
			_stars(r, 4.0)
			var pc := Vector2(r.position.x + r.size.x * 0.2, r.end.y + r.size.y * 0.55)
			var pr := r.size.y * 0.85
			draw_circle(pc, pr + 3.0, Color("#9FE1CB", 0.25))
			draw_circle(pc, pr, Color("#5F4A3A"))
			draw_circle(pc + Vector2(14, 10), pr * 0.8, Color("#8A6E52"))
			draw_circle(pc + Vector2(pr * 0.35, -pr * 0.55), pr * 0.18, Color("#5DCAA5", 0.35))
			var tex := _texture(player_ship)
			if tex:
				var s := fit_scale(tex.get_size(), r.size * Vector2(0.45, 0.5))
				var p := ease(clampf(_time / 5.0, 0.0, 1.0), -2.0)
				var pos := Vector2(r.position.x + 30, r.end.y - 12).lerp(c + Vector2(r.size.x * 0.15, -8), p)
				_engine_glow(pos - Vector2(tex.get_width() * s / 2.0, 0), s)
				_sprite(tex, pos, s)
		"kristall":
			_stars(r, 2.0, 40)
			_crystal(c, bool(params.get("bruch", false)))
		"jaeger":
			var calm := bool(params.get("ruhe", false))
			_stars(r, 0.0 if calm else 60.0, 60, 0.0 if calm else 6.0)
			var tex := _ship_texture("jaeger_fregatte")
			if tex:
				var s := fit_scale(tex.get_size(), r.size * Vector2(0.3, 0.38))
				var fade := clampf(1.0 - _time / 3.5, 0.0, 1.0) if calm else 1.0
				for k in 3:
					var off := [Vector2(10, 0), Vector2(-r.size.x * 0.22, -r.size.y * 0.27), Vector2(-r.size.x * 0.22, r.size.y * 0.27)][k] as Vector2
					var pos := c + off + Vector2(0, roundf(sin(_clock * 1.3 + k) * 2.0))
					var w := tex.get_width() * s
					for ring in 2:
						var rr := fmod(_clock * 18.0 + ring * 12.0, 24.0)
						_ellipse(pos - Vector2(w / 2.0 + 4.0, 0), 3.0 + rr * 0.3, 8.0 + rr, Color(COLOR_FOLD, (1.0 - rr / 24.0) * fade), 1.0)
					if not calm:
						_engine_glow(pos - Vector2(w / 2.0, 0), s, Color("#E24B4A"))
					_sprite(tex, pos, s, Color(1, 1, 1, 1.0 if not calm else 0.55 + 0.45 * fade), true)
		"sprung":
			var speed := 8.0 + maxf(_time - 1.0, 0.0) * 160.0
			_stars(r, speed, 70, clampf((_time - 1.0) * 30.0, 0.0, 40.0))
			var tex := _texture(player_ship)
			if tex and _time < 1.7:
				var s := fit_scale(tex.get_size(), r.size * Vector2(0.5, 0.55))
				var stretch := 1.0 + maxf(_time - 1.2, 0.0) * 6.0
				var dest := tex.get_size() * s
				var pos := c + Vector2(maxf(_time - 1.2, 0.0) * 300.0, 0)
				_engine_glow(pos - Vector2(dest.x / 2.0, 0), s)
				draw_texture_rect(tex, Rect2((pos - Vector2(dest.x * stretch / 2.0, dest.y / 2.0)).round(), Vector2(dest.x * stretch, dest.y)), false,
					Color(1.4, 1.5, 1.8, clampf(1.0 - (_time - 1.2) * 2.0, 0.0, 1.0)) if _time > 1.2 else Color.WHITE)
			var flash := clampf(1.0 - absf(_time - 1.55) * 2.5, 0.0, 1.0)
			if flash > 0.0:
				draw_rect(r, Color(1, 1, 1, flash * 0.85))
		"echos":
			for i in 60:
				var x := r.position.x + fmod(i * 73.13 + 11.0, r.size.x)
				var y := r.position.y + fmod(i * 41.71 + 5.0, r.size.y)
				draw_rect(Rect2(Vector2(x, y).floor(), Vector2.ONE), COLOR_STAR)
				if i % 3 == 0:
					draw_rect(Rect2(Vector2(x + 4, y + 1).floor(), Vector2.ONE), Color(COLOR_FOLD, 0.25 + 0.25 * sin(_clock * 3.0 + i)))
			var sun := c + Vector2(r.size.x * 0.12, -6)
			draw_circle(sun, 22.0, Color("#FAC775", 0.12))
			draw_circle(sun, 13.0, Color("#FAC775"))
			draw_circle(sun, 9.0, Color("#FDE6BF"))
			var ghost := clampf(1.0 - fmod(_time, 6.0) / 6.0, 0.0, 1.0) * (0.75 + 0.25 * sin(_clock * 17.0))
			draw_circle(sun + Vector2(22, -9), 13.0, Color(COLOR_FOLD, 0.55 * ghost))
			draw_circle(sun + Vector2(22, -9), 9.0, Color("#D9CCF2", 0.5 * ghost))
			var sx := r.position.x + fmod(_time * 70.0, r.size.x)
			draw_line(Vector2(sx, r.position.y), Vector2(sx, r.end.y), Color(COLOR_OWN, 0.25), 1.0)
		"faltung":
			_stars(r, 1.0, 40)
			var a := c + Vector2(-34, 0)
			draw_circle(a, 36.0, Color("#185FA5"))
			draw_circle(a + Vector2(-4, -3), 30.0, Color("#85B7EB"))
			draw_circle(a + Vector2(-10, -9), 12.0, Color("#D3E6F8"))
			var bx := lerpf(c.x + r.size.x * 0.45, c.x + 6.0, ease(clampf(_time / 2.5, 0.0, 1.0), -2.0))
			var b := Vector2(bx, c.y + 4)
			var torn := maxf(_time - 3.2, 0.0)
			var alpha := clampf(1.0 - torn * 2.0, 0.0, 1.0)
			draw_circle(b, 34.0, Color("#72243E", 0.7 * alpha))
			draw_circle(b + Vector2(5, -4), 26.0, Color(COLOR_FOLD, 0.55 * alpha))
			if _time > 1.5 and torn < 0.6:
				var seam := PackedVector2Array()
				var sx := (a.x + 36.0 + b.x - 34.0) / 2.0
				for k in 13:
					seam.append(Vector2(sx + sin(_clock * 14.0 + k) * 3.0, c.y - 30 + k * 5))
				draw_polyline(seam, Color(COLOR_TITLE, 0.9), 1.0)
			if torn > 0.0:
				for k in 9:
					var ang := TAU * k / 9.0 + 0.4
					var d := 30.0 + torn * 40.0
					var p := b + Vector2(cos(ang), sin(ang)) * d
					var f := clampf(1.0 - torn / 2.5, 0.0, 1.0)
					draw_colored_polygon(PackedVector2Array([p, p + Vector2(4, 1).rotated(ang + torn), p + Vector2(1, 4).rotated(ang - torn)]),
						Color(COLOR_FOLD, f))
		"funk":
			var col := Color(str(params.get("color", "#5DCAA5")))
			var box := Rect2((c - Vector2(r.size.x * 0.3, r.size.y * 0.32)).floor(), Vector2(r.size.x * 0.6, r.size.y * 0.64).floor())
			draw_rect(box, Color("#0A0B16"))
			draw_rect(box.grow(-0.5), Color("#363E58"), false, 1.0)
			for gx in range(1, 6):
				var x := box.position.x + box.size.x * gx / 6.0
				draw_line(Vector2(x, box.position.y + 2), Vector2(x, box.end.y - 2), Color("#161B2B"), 1.0)
			var pts := PackedVector2Array()
			var amp := box.size.y * 0.3 * (0.4 + 0.6 * absf(sin(_clock * 2.1) * sin(_clock * 3.7 + 1.0)))
			for k in int(box.size.x / 2.0):
				var x := box.position.x + 2 + k * 2.0
				var y := box.get_center().y + sin(k * 0.45 + _clock * 11.0) * amp * sin(k * 0.07 + _clock * 1.3)
				pts.append(Vector2(x, roundf(y)))
			draw_polyline(pts, col, 1.0)
			if fmod(_clock, 1.0) < 0.6:
				draw_circle(box.position + Vector2(8, 8), 2.0, HudStyle.COLOR_BAD)
		"station":
			_stars(r, 1.5, 50)
			var sc := c + Vector2(r.size.x * 0.12, 0)
			var rad := minf(r.size.y * 0.36, 52.0)
			draw_arc(sc, rad, 0.0, TAU, 64, Color("#5A6370"), 6.0)
			draw_arc(sc, rad - 2.0, 0.0, TAU, 64, Color("#A9B0BB"), 1.0)
			for k in 4:
				var ang := _clock * 0.15 + TAU * k / 4.0
				draw_line(sc + Vector2(cos(ang), sin(ang)) * 10.0, sc + Vector2(cos(ang), sin(ang)) * (rad - 3.0), Color("#5A6370"), 2.0)
			draw_circle(sc, 12.0, Color("#747D8A"))
			draw_circle(sc, 6.0, Color("#363E58"))
			for k in 12:
				var ang := _clock * 0.15 + TAU * k / 12.0
				var on := fmod(_clock * 1.5 + k * 0.37, 1.0) < 0.5
				draw_rect(Rect2((sc + Vector2(cos(ang), sin(ang)) * rad - Vector2.ONE).floor(), Vector2(2, 2)),
					HudStyle.COLOR_GOLD if (on and k % 2 == 0) else (COLOR_OWN if on else Color("#363E58")))
			var tex := _texture(player_ship)
			if tex:
				var s := fit_scale(tex.get_size(), Vector2(40, 22))
				var pos := Vector2(r.position.x + 24, c.y + 10).lerp(sc - Vector2(rad + 26, -6), ease(clampf(_time / 6.0, 0.0, 1.0), -1.6))
				_sprite(tex, pos, s)
		"tor":
			_stars(r, 1.0, 50)
			var gate := c + Vector2(r.size.x * 0.28, 0)
			_ellipse(gate, 16.0, r.size.y * 0.38, Color("#378ADD"), 3.0)
			_ellipse(gate, 12.0, r.size.y * 0.32, Color("#85B7EB", 0.35 + 0.25 * sin(_clock * 4.0)), 1.0)
			_flagship(c + Vector2(-r.size.x * 0.06, 0), r, 1.0)
		"wrack":
			_stars(r, 1.0, 50)
			_wreck(c, r, str(params.get("ship", "")))
		"flaggschiff_fall":
			_stars(r, 0.5, 50)
			_flagship(c, r, clampf(1.0 - maxf(_time - 4.0, 0.0) / 3.0, 0.25, 1.0))
		"saal":
			_hall(r, c)
		"gefalteter":
			for k in 8:
				var y := r.position.y + fposmod(k * 23.0 + _clock * 40.0 * (1 + k % 3), r.size.y)
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(COLOR_FOLD_GHOST, 0.06), 1.0)
			var tex := CrewArt.portrait("mensch")
			if tex:
				var s := fit_scale(tex.get_size() * 4.0, r.size * 0.8) * 4.0
				var shift := 3.0 + 2.0 * sin(_clock * 2.7)
				_sprite(tex, c + Vector2(-shift, 0), s, Color(COLOR_FOLD, 0.3))
				_sprite(tex, c + Vector2(shift, 1), s, Color(COLOR_FOLD_GHOST, 0.3))
				var flicker := 0.55 + 0.35 * sin(_clock * 23.0) * sin(_clock * 3.1)
				_sprite(tex, c, s, Color(0.75, 0.95, 1.0, flicker))
		_:
			_stars(r, 2.0)


func _engine_glow(rear: Vector2, scale: float, color := Color("#EF9F27")) -> void:
	var flick := 0.6 + 0.4 * sin(_clock * 31.0)
	draw_circle(rear - Vector2(3, 0) * scale * 2.0, 5.0 * scale * 2.0 * flick, Color(color, 0.35))
	draw_circle(rear - Vector2(1, 0), 2.5 * scale * 2.0, Color(color, 0.8 * flick))


## Der Datenkristall: Facetten, Kern und Leuchten im Takt; `broken` zerspringt er nach 1 s.
func _crystal(c: Vector2, broken: bool) -> void:
	var b := _beat()
	var shatter := maxf(_time - 1.0, 0.0) if broken else 0.0
	if shatter <= 0.0:
		draw_circle(c, 34.0 + 10.0 * b, Color(COLOR_OWN, 0.06 + 0.08 * b))
		draw_circle(c, 22.0 + 5.0 * b, Color("#85B7EB", 0.10 + 0.12 * b))
	var pts := [Vector2(0, -36), Vector2(13, -18), Vector2(13, 18), Vector2(0, 36), Vector2(-13, 18), Vector2(-13, -18)]
	var shards := [[0, 1, 5], [1, 2, 5], [2, 4, 5], [2, 3, 4]]
	var colors := [Color("#D3E6F8"), Color("#378ADD"), Color("#85B7EB"), Color("#185FA5")]
	for i in shards.size():
		var dir := Vector2([-1, 1, -1, 1][i], [-1, -0.3, 0.3, 1][i]).normalized()
		var off: Vector2 = dir * shatter * 50.0
		var poly := PackedVector2Array()
		for k: int in shards[i]:
			poly.append(c + off + (pts[k] as Vector2).rotated(shatter * (0.5 + i * 0.3)))
		var col: Color = colors[i]
		col.a = clampf(1.0 - shatter * 0.5, 0.0, 1.0)
		draw_colored_polygon(poly, col)
	if shatter <= 0.0:
		draw_line(c + Vector2(0, -36), c + Vector2(0, 36), Color("#E6F6FF", 0.5 + 0.5 * b), 1.0)
		draw_circle(c, 4.0 + 3.0 * b, Color("#E6F6FF", 0.5 + 0.5 * b))
	var flash := clampf(1.0 - absf(shatter - 0.05) * 4.0, 0.0, 1.0) if broken and _time > 1.0 else 0.0
	if flash > 0.0:
		draw_circle(c, 60.0, Color(1, 1, 1, flash * 0.7))


## Flaggschiff mit Faltkern-Ringen und Doppelbild; `life` < 1 dunkelt es ab (nach dem Sieg).
func _flagship(c: Vector2, r: Rect2, life: float) -> void:
	var tex := _ship_texture("boss_flaggschiff")
	if tex == null:
		return
	var s := fit_scale(tex.get_size(), r.size * Vector2(0.55, 0.75))
	for ring in 3:
		var rr := fmod(_clock * 22.0 * life + ring * 20.0, 60.0)
		_ellipse(c, 30.0 + rr * 0.6, 20.0 + rr * 0.9, Color(COLOR_FOLD, (1.0 - rr / 60.0) * 0.7 * life), 1.0)
	var ghost := 3.0 + 3.0 * sin(_clock * 3.0)
	_sprite(tex, c + Vector2(ghost, -1), s, Color(COLOR_FOLD, 0.25 * life))
	_sprite(tex, c - Vector2(ghost, -1), s, Color(COLOR_FOLD_GHOST, 0.2 * life))
	_sprite(tex, c, s, Color(life, life, life, 1.0))


## Wrack: das Schiff in zwei Hälften, die auseinandertreiben, Funken an der Bruchkante.
func _wreck(c: Vector2, r: Rect2, ship_id: String) -> void:
	var tex := _ship_texture(ship_id)
	if tex == null:
		return
	var s := fit_scale(tex.get_size(), r.size * Vector2(0.6, 0.8))
	var half := Vector2(tex.get_width() / 2.0, tex.get_height())
	var drift := minf(_time, 8.0) * 4.0
	var tilt := minf(_time, 8.0) * 0.03
	var hw := half.x * s / 2.0
	_sprite(tex, c + Vector2(-hw - drift, drift * 0.2), s, Color(0.8, 0.8, 0.85), false, -tilt, Rect2(Vector2.ZERO, half))
	_sprite(tex, c + Vector2(hw + drift, -drift * 0.2), s, Color(0.8, 0.8, 0.85), false, tilt, Rect2(Vector2(half.x, 0), half))
	for k in 10:
		var y := c.y + (fmod(k * 37.0, half.y * s) - half.y * s / 2.0)
		if fmod(_clock * 3.0 + k * 0.41, 1.0) < 0.35:
			draw_rect(Rect2(Vector2(c.x + sin(k * 7.0) * drift, y).floor(), Vector2(1, 1)), Color("#EF9F27") if k % 2 else Color("#FAC775"))
	for k in 6:
		var p := c + Vector2(cos(k * 1.7), sin(k * 2.3)) * (12.0 + _time * (6.0 + k))
		draw_rect(Rect2(p.floor(), Vector2(2, 1)), Color("#5A6370"))
	var flash := clampf(1.0 - _time * 3.0, 0.0, 1.0)
	if flash > 0.0:
		draw_circle(c, 40.0, Color("#FDE6BF", flash * 0.8))


## Großer Saal von Haven Prime: Bögen, Säulen, alle Spezies im Halbkreis um das Podium.
func _hall(r: Rect2, c: Vector2) -> void:
	draw_rect(r, Color("#0A0B16"))
	draw_rect(Rect2(r.position.x, c.y + 6, r.size.x, r.end.y - c.y - 6), Color("#161B2B"))
	var arches := maxi(int(r.size.x / 70.0), 4)
	for k in arches:
		var x := r.position.x + (k + 0.5) * r.size.x / arches
		draw_arc(Vector2(x, r.position.y + 34), 26.0, PI, TAU, 20, Color("#363E58"), 2.0)
		draw_rect(Rect2(x - 28, r.position.y + 34, 4, c.y - r.position.y - 28), Color("#242A3D"))
	var podium := Vector2(c.x, c.y + 14)
	draw_rect(Rect2(podium - Vector2(10, 0), Vector2(20, 10)), Color("#5A6370"))
	var b := _beat()
	draw_circle(podium - Vector2(0, 6), 8.0 + 3.0 * b, Color(COLOR_OWN, 0.15 + 0.15 * b))
	draw_colored_polygon(PackedVector2Array([podium + Vector2(0, -13), podium + Vector2(3, -6), podium + Vector2(0, -1), podium + Vector2(-3, -6)]), Color("#85B7EB"))
	var species := ["mensch", "veyari", "kithra", "ormok", "petrani", "androide"]
	for row in 2:
		for k in species.size():
			var ang := PI * (0.12 + 0.76 * k / (species.size() - 1.0))
			var rx := r.size.x * (0.26 + 0.1 * row)
			var p := podium + Vector2(-cos(ang) * rx, sin(ang) * 18.0 + 8.0 + row * 16.0)
			var tex := CrewArt.portrait(species[(k + row * 3) % species.size()])
			if tex:
				_sprite(tex, p, 0.5, Color(0.85, 0.85, 0.95) if row == 0 else Color(0.6, 0.6, 0.7))
