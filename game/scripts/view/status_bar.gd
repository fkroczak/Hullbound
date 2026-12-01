class_name StatusBar
extends Control
## Oben links (wie im Mockup): Kasten mit Hülle (Symbol, Segmente und Zahl), darunter die
## Schildschichten als Kreise, Luft und Ausweichchance. Symbole statt Wörtern, damit es
## ohne Sprache lesbar ist.
## Verlorene Hüllenpunkte leuchten kurz rot nach.

const SEG := 3
const HULL_X := 13.0
## Erster Schildkreis (links davon das Schild-Symbol).
const SHIELD_X := 17.0

var state: ShipState
var _ghost := 0.0
var _time := 0.0
## Änderung der Luft je Sekunde (geglättet), für den Pfeil hinter „O2“.
var _air_rate := 0.0
var _air_last := -1.0


func setup(p_state: ShipState) -> void:
	state = p_state
	_ghost = state.hull
	custom_minimum_size = Vector2(_box_width(), 24.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _box_width() -> float:
	var hull_row := HULL_X + state.max_hull * _seg() + 26.0
	# Zweite Zeile: Schildkreise, Schild-Restzeit, O2 mit Pfeil, Ausweichen
	var row2 := SHIELD_X - 2.0 + maxi(state.max_shield_layers(), 1) * 10.0 + HudStyle.text_width("O2 100 %") + 12.0 \
		+ 9.0 + HudStyle.text_width("60 %") + 4.0
	var shield_label := _shield_label()
	if shield_label != "":
		row2 += HudStyle.text_width(shield_label) + 6.0
	return ceilf(maxf(hull_row, row2))


## Schild-Restzeit mit Bonus („2.1s +15%“), leer, wenn alle Schichten stehen oder nichts lädt.
func _shield_label() -> String:
	if state.shield_layers >= state.max_shield_layers() or state.shield_progress <= 0.0:
		return ""
	var label := HudStyle.seconds(state.shield_seconds_left())
	var extra := HudStyle.bonus(state.skill_factor("schilde"))
	return label + (" " + extra if extra != "" else "")


## Breite eines Hüllensegments: 3 px, ab mehr als 30 Hülle (Panzerung) 2 px, damit die Leiste passt.
func _seg() -> int:
	return SEG if state.max_hull <= 30 else 2


func _process(delta: float) -> void:
	if not state:
		return
	_time += delta
	var air := state.average_oxygen()
	if _air_last >= 0.0 and delta > 0.0:
		_air_rate = lerpf(_air_rate, (air - _air_last) / delta, minf(delta * 2.0, 1.0))
	_air_last = air
	_ghost = move_toward(_ghost, state.hull, delta * 4.0) if _ghost > state.hull else float(state.hull)
	if size.x != _box_width():
		custom_minimum_size.x = _box_width()
		size.x = custom_minimum_size.x
	queue_redraw()


func _draw() -> void:
	if not state:
		return
	var box := Rect2(Vector2.ZERO, Vector2(size.x, 24))
	HudStyle.box(self, box)
	var ratio := float(state.hull) / maxf(state.max_hull, 1)
	var color := HudStyle.COLOR_OK if ratio > 0.5 else (HudStyle.COLOR_WARN if ratio > 0.25 else HudStyle.COLOR_BAD)
	if ratio <= 0.25 and fmod(_time, 0.8) < 0.4:
		color = color.lightened(0.4)
	HudStyle.icon(self, Vector2(3, 3), "hull", HudStyle.COLOR_TEXT)
	var x0 := HULL_X
	for i in state.max_hull:
		var rect := Rect2(Vector2(x0 + i * _seg(), 3), Vector2(_seg() - 1, 7))
		if i < state.hull:
			draw_rect(rect, color)
		elif i < ceili(_ghost):
			draw_rect(rect, Color(HudStyle.COLOR_BAD, 0.5 + 0.5 * sin(_time * 20.0)))
		else:
			draw_rect(rect, HudStyle.COLOR_OFF)
	HudStyle.text(self, Vector2(x0 + state.max_hull * _seg() + 3, 10), "%d" % state.hull, color)
	# Schildschichten als Kreise, die gerade ladende füllt sich
	HudStyle.icon(self, Vector2(3, 14), "shield", HudStyle.COLOR_SHIELD)
	for i in maxi(state.max_shield_layers(), 1):
		var c := Vector2(SHIELD_X + i * 10, 17)
		var up := i < state.shield_layers
		draw_circle(c, 4.0, HudStyle.COLOR_SHIELD if up else HudStyle.COLOR_OFF)
		if not up:
			draw_arc(c, 3.5, 0, TAU, 12, HudStyle.COLOR_SHIELD.darkened(0.3), 1.0)
			if i == state.shield_layers and state.shield_progress > 0.0:
				draw_arc(c, 2.0, -PI / 2, -PI / 2 + TAU * state.shield_progress, 10, HudStyle.COLOR_SHIELD, 2.0)
	var x := SHIELD_X - 2.0 + maxi(state.max_shield_layers(), 1) * 10.0
	# Restzeit bis zur nächsten Schicht; grün mit Bonus, wenn jemand an der Schildkonsole sitzt
	var shield_label := _shield_label()
	if shield_label != "":
		var fast := state.skill_factor("schilde") > 1.001
		HudStyle.text(self, Vector2(x, 21), shield_label, HudStyle.COLOR_OK if fast else HudStyle.COLOR_SHIELD)
		x += HudStyle.text_width(shield_label) + 6.0
	# Luft und Ausweichen rechts daneben in derselben Zeile
	var air := state.average_oxygen()
	var air_color := HudStyle.COLOR_TEXT if air > 0.5 else (HudStyle.COLOR_WARN if air > 0.25 else HudStyle.COLOR_BAD)
	var line_a := "O2 %d %%" % roundi(air * 100.0)
	HudStyle.text(self, Vector2(x, 21), line_a, air_color)
	x += HudStyle.text_width(line_a) + 2.0
	# Pfeil: Luft wird knapp (rot, nach unten) oder füllt sich auf (grün, nach oben)
	if absf(_air_rate) > 0.002 and not (air >= 0.999 and _air_rate > 0.0):
		var up := _air_rate > 0.0
		var tip := Vector2(x + 2.5, 14.5 if up else 20.5)
		var base_y := 19.5 if up else 15.5
		draw_colored_polygon(PackedVector2Array([tip, Vector2(x, base_y), Vector2(x + 5, base_y)]),
			HudStyle.COLOR_OK if up else HudStyle.COLOR_BAD)
	x += 6.0 + 4.0
	HudStyle.icon(self, Vector2(x, 14), "evade", HudStyle.COLOR_TEXT)
	HudStyle.text(self, Vector2(x + 9.0, 21), "%d %%" % roundi(state.evasion() * 100.0), HudStyle.COLOR_TEXT)
