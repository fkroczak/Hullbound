class_name StatusBar
extends Control
## Oben links (wie im Mockup): Kasten mit zwei Zeilen. Oben Hülle (Symbol, Segmente, Zahl); unten
## die Schildschichten als kleine Wappen (Schildform, damit sie nicht wie Luftblasen aussehen) mit
## Restzeit, dann durch Trennstriche abgesetzt Luft („O2“) und Ausweichchance. Die Breite ergibt sich
## genau aus dem Inhalt der längeren Zeile.
## Symbole statt Wörtern, damit es ohne Sprache lesbar ist.
## Verlorene Hüllenpunkte leuchten kurz rot nach.

const SEG := 3
const HULL_X := 13.0
## Erstes Schildwappen und Abstand der Wappen. Kein eigenes Schild-Symbol davor: Die Wappen haben
## Schildform, ein Symbol daneben sähe aus wie eine Schicht mehr.
const SHIELD_X := 3.0
const PIP_STEP := 8.0
## Schildwappen 7 × 8: Umriss und Füllung (X), von oben nach unten.
const PIP := ["XXXXXXX", "XXXXXXX", "XXXXXXX", "XXXXXXX", ".XXXXX.", ".XXXXX.", "..XXX..", "...X..."]
## Abstand zwischen zwei Gruppen (mit Trennstrich in der Mitte).
const GROUP_GAP := 9.0

var state: ShipState
var _ghost := 0.0
var _time := 0.0
## Änderung der Luft je Sekunde (geglättet), für den Pfeil hinter „O2“. „O2“ zeigt die Luft im
## schlechtesten Raum mit eigener Crew (ShipState.crew_air), nicht den Schnitt: Ein leerer Raum,
## in dem jemand steht, fiele im Schnitt kaum auf.
var _air_rate := 0.0
var _air_last := -1.0


func setup(p_state: ShipState) -> void:
	state = p_state
	_ghost = state.hull
	custom_minimum_size = Vector2(_box_width(), 24.0)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _box_width() -> float:
	return ceilf(maxf(_row1_width(), _row2_width()) + 3.0)


## Hülle mit Zahl.
func _row1_width() -> float:
	return HULL_X + state.max_hull * _seg() + 2.0 + HudStyle.text_width("%d" % state.max_hull)


## Schildwappen und Restzeit | O2 mit Pfeil | Ausweichen.
func _row2_width() -> float:
	var w := SHIELD_X + maxi(state.max_shield_layers(), 1) * PIP_STEP
	var shield_label := _shield_label()
	if shield_label != "":
		w += 2.0 + HudStyle.text_width(shield_label)
	w += GROUP_GAP + HudStyle.text_width("O2 100 %") + 7.0
	return w + GROUP_GAP + 9.0 + HudStyle.text_width("%d %%" % roundi(state.evasion() * 100.0))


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
	var air := state.crew_air()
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
	# Schildschichten als Wappen, das gerade ladende füllt sich von unten
	for i in maxi(state.max_shield_layers(), 1):
		var fill := 1.0 if i < state.shield_layers else (state.shield_progress if i == state.shield_layers else 0.0)
		_shield_pip(Vector2(SHIELD_X + i * PIP_STEP, 14), fill)
	var x := SHIELD_X + maxi(state.max_shield_layers(), 1) * PIP_STEP
	# Restzeit bis zur nächsten Schicht; grün mit Bonus, wenn jemand an der Schildkonsole sitzt
	var shield_label := _shield_label()
	if shield_label != "":
		var fast := state.skill_factor("schilde") > 1.001
		HudStyle.text(self, Vector2(x + 2.0, 21), shield_label, HudStyle.COLOR_OK if fast else HudStyle.COLOR_SHIELD)
		x += 2.0 + HudStyle.text_width(shield_label)
	x += GROUP_GAP
	_divider(x - GROUP_GAP / 2.0, 13.0)
	# Luft: schlechtester Raum mit Crew (violett = knapp, wie die Räume im Schiff)
	var air := state.crew_air()
	var air_color := HudStyle.COLOR_TEXT if air > 0.5 else (HudStyle.COLOR_WARN if air > 0.25 else HudStyle.COLOR_AIR)
	if air < ShipState.O2_LOW and fmod(_time, 0.6) < 0.3:
		air_color = air_color.lightened(0.5)  # jemand erstickt
	var evade_x := x + HudStyle.text_width("O2 100 %") + 7.0 + GROUP_GAP  # feste Stelle, Wert schwankt
	HudStyle.text(self, Vector2(x, 21), "O2", HudStyle.COLOR_DIM if air > 0.5 else air_color)
	x += HudStyle.text_width("O2 ")
	var value := "%d %%" % roundi(air * 100.0)
	HudStyle.text(self, Vector2(x, 21), value, air_color)
	x += HudStyle.text_width(value) + 2.0
	# Pfeil: Luft wird knapp (violett, nach unten) oder füllt sich auf (grün, nach oben)
	if absf(_air_rate) > 0.002 and not (air >= 0.999 and _air_rate > 0.0):
		var up := _air_rate > 0.0
		var tip := Vector2(x + 2.5, 14.5 if up else 20.5)
		var base_y := 19.5 if up else 15.5
		draw_colored_polygon(PackedVector2Array([tip, Vector2(x, base_y), Vector2(x + 5, base_y)]),
			HudStyle.COLOR_OK if up else HudStyle.COLOR_AIR)
	x = evade_x
	_divider(x - GROUP_GAP / 2.0, 13.0)
	HudStyle.icon(self, Vector2(x, 14), "evade", HudStyle.COLOR_TEXT)
	HudStyle.text(self, Vector2(x + 9.0, 21), "%d %%" % roundi(state.evasion() * 100.0), HudStyle.COLOR_TEXT)


## Senkrechter Trennstrich zwischen zwei Gruppen einer Zeile.
func _divider(x: float, y: float) -> void:
	draw_rect(Rect2(roundf(x), y, 1, 9), Color(HudStyle.COLOR_EDGE, 0.7))


## Ein Schildwappen: `fill` 1 = Schicht steht, 0 = leer, dazwischen lädt sie (von unten).
func _shield_pip(pos: Vector2, fill: float) -> void:
	var filled_from := PIP.size() - roundi(fill * PIP.size())
	for y in PIP.size():
		var row: String = PIP[y]
		for x in row.length():
			if row[x] != "X":
				continue
			var edge := y == 0 or x == 0 or x == row.length() - 1 or row[x - 1] != "X" or row[x + 1] != "X" \
				or y == PIP.size() - 1 or (PIP[y + 1] as String)[x] != "X"
			var color := HudStyle.COLOR_OFF
			if y >= filled_from:
				color = HudStyle.COLOR_SHIELD if fill >= 1.0 else HudStyle.COLOR_SHIELD.darkened(0.25)
			elif edge:
				color = HudStyle.COLOR_SHIELD.darkened(0.45)
			draw_rect(Rect2(pos + Vector2(x, y), Vector2.ONE), color)
