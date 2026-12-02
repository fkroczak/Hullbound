class_name ResourceBar
extends Control
## Oben neben der Statusanzeige, zwei Zeilen: oben Treibstoff (Kanister) und Rohstoffe (Zahnrad),
## unten Luft („O2“ mit Pfeil) und Ausweichchance. Der Sektor steht auf der Sternenkarte.
## „O2“ zeigt die Luft im schlechtesten Raum mit eigener Crew (ShipState.crew_air), nicht den
## Schnitt: Ein leerer Raum, in dem jemand steht, fiele im Schnitt kaum auf.
## Die Breite ergibt sich aus dem Inhalt (mit Platz für dreistellige Werte), damit nichts springt.

const PAD := 5.0
const GROUP_GAP := 9.0

var run: RunState
var _time := 0.0
## Änderung der Luft je Sekunde (geglättet), für den Pfeil hinter „O2“.
var _air_rate := 0.0
var _air_last := -1.0


func setup(p_run: RunState) -> void:
	run = p_run
	custom_minimum_size = Vector2(content_width(), 24)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Breite für den längsten Inhalt: „O2 100 %“ mit Pfeil | Ausweichen „100 %“ bzw. Treibstoff und
## Rohstoffe mit drei Stellen.
func content_width() -> float:
	var row1 := 9.0 + HudStyle.text_width("999") + GROUP_GAP + 9.0 + HudStyle.text_width("9999")
	var row2 := HudStyle.text_width("O2 100 %") + 7.0 + GROUP_GAP + 9.0 + HudStyle.text_width("100 %")
	return ceilf(PAD * 2.0 + maxf(row1, row2))


func _process(delta: float) -> void:
	if not run:
		return
	_time += delta
	var air := run.ship.crew_air()
	if _air_last >= 0.0 and delta > 0.0:
		_air_rate = lerpf(_air_rate, (air - _air_last) / delta, minf(delta * 2.0, 1.0))
	_air_last = air
	queue_redraw()


func _draw() -> void:
	if not run:
		return
	HudStyle.box(self, Rect2(Vector2.ZERO, size))
	var col2 := PAD + HudStyle.text_width("O2 100 %") + 7.0 + GROUP_GAP  # zweite Spalte, beide Zeilen
	# Zeile 1: Treibstoff | Rohstoffe
	var fuel_color := HudStyle.COLOR_BAD if run.fuel < run.jump_cost() else (HudStyle.COLOR_WARN if run.fuel <= 2 else HudStyle.COLOR_FUEL)
	HudStyle.icon(self, Vector2(PAD, 3), "fuel", fuel_color)
	HudStyle.text(self, Vector2(PAD + 9.0, 10), "%d" % run.fuel, fuel_color)
	HudStyle.icon(self, Vector2(col2, 3), "scrap", HudStyle.COLOR_SCRAP)
	HudStyle.text(self, Vector2(col2 + 9.0, 10), "%d" % run.scrap, HudStyle.COLOR_SCRAP)
	_divider(col2 - GROUP_GAP / 2.0, 2.0)
	# Zeile 2: Luft (violett = knapp, wie die Räume im Schiff) | Ausweichen
	var ship := run.ship
	var air := ship.crew_air()
	var air_color := HudStyle.COLOR_TEXT if air > 0.5 else (HudStyle.COLOR_WARN if air > 0.25 else HudStyle.COLOR_AIR)
	if air < ShipState.O2_LOW and fmod(_time, 0.6) < 0.3:
		air_color = air_color.lightened(0.5)  # jemand erstickt
	var x := PAD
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
	_divider(col2 - GROUP_GAP / 2.0, 13.0)
	HudStyle.icon(self, Vector2(col2, 14), "evade", HudStyle.COLOR_TEXT)
	HudStyle.text(self, Vector2(col2 + 9.0, 21), "%d %%" % roundi(ship.evasion() * 100.0), HudStyle.COLOR_TEXT)


## Senkrechter Trennstrich zwischen zwei Spalten.
func _divider(x: float, y: float) -> void:
	draw_rect(Rect2(roundf(x), y, 1, 9), Color(HudStyle.COLOR_EDGE, 0.7))
