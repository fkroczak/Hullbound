class_name HudStyle
extends RefCounted
## Gemeinsamer Look der Bedienelemente nach dem Mockup (art/pixel/hud_kampf_pixel.png):
## dunkle Kästen mit blauem Rahmen, Beschriftung in Versalien, Akzentfarben aus der Palette.

const FONT_SIZE := 8
const COLOR_BG := Color("#0A0B16", 0.9)
const COLOR_EDGE := Color("#185FA5")
const COLOR_EDGE_HI := Color("#378ADD")
const COLOR_TEXT := Color("#C4CAD3")
const COLOR_DIM := Color("#747D8A")
const COLOR_OFF := Color("#2A2F3A")
const COLOR_OK := Color("#5DCAA5")
const COLOR_WARN := Color("#FAC775")
const COLOR_BAD := Color("#E24B4A")
## Höchster Schwierigkeitsgrad (Wahnsinn).
const COLOR_INSANE := Color("#B57BEB")
const COLOR_FUEL := Color("#EF9F27")
const COLOR_SCRAP := Color("#A9B0BB")
const COLOR_SHIELD := Color("#85B7EB")
## Luftmangel: violett (und im Schiff schraffiert), damit er sich klar vom Rot für Schaden abhebt.
const COLOR_AIR := Color("#9D8CFF")
const COLOR_GOLD := Color("#FAC775")


static func font() -> Font:
	return ThemeDB.fallback_font


## Kasten mit Rahmen; `edge` überschreibt die Rahmenfarbe.
static func box(ci: CanvasItem, rect: Rect2, edge := COLOR_EDGE, fill := COLOR_BG) -> void:
	ci.draw_rect(rect, fill)
	ci.draw_rect(rect.grow(-0.5), edge, false, 1.0)


## Faktor als kurzer Text: 2.0 -> "2", 1.5 -> "1.5".
static func factor(x: float) -> String:
	return str(roundi(x)) if is_equal_approx(x, roundf(x)) else str(snappedf(x, 0.1))


## Restzeit kurz: 3.4 -> "3.4s", ab 10 s ganze Sekunden.
static func seconds(x: float) -> String:
	return "%ds" % ceili(x) if x >= 10.0 else "%.1fs" % x


## Tempo-Bonus als Text: 1.25 -> "+25%", 0.8 -> "-20%", 1 -> "".
static func bonus(f: float) -> String:
	var p := roundi((f - 1.0) * 100.0)
	return "" if p == 0 else ("+%d%%" % p if p > 0 else "%d%%" % p)


static func text(ci: CanvasItem, pos: Vector2, value: String, color := COLOR_TEXT, width := -1.0, size := FONT_SIZE) -> void:
	ci.draw_string(font(), pos, value, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)


static func text_width(value: String, size := FONT_SIZE) -> float:
	return font().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Kleiner Stern (5×5) für den Captain.
static func star(ci: CanvasItem, pos: Vector2, color := COLOR_GOLD) -> void:
	ci.draw_rect(Rect2(pos + Vector2(2, 0), Vector2(1, 5)), color)
	ci.draw_rect(Rect2(pos + Vector2(0, 2), Vector2(5, 1)), color)
	ci.draw_rect(Rect2(pos + Vector2(1, 1), Vector2(3, 3)), color)


## Pixel-Symbole (7×7) statt Wörtern, damit die Anzeige ohne Sprache auskommt.
const ICONS := {
	# Kanister mit Querstreifen
	"fuel": [".XX....", "XXXXXX.", "X.XXXXX", "XX.XXXX", "XXX.XXX", "XXXX.XX", "XXXXXXX"],
	# Zahnrad
	"scrap": [".X.X.X.", "XXXXXXX", ".XX.XX.", "XX...XX", ".XX.XX.", "XXXXXXX", ".X.X.X."],
	# Schiffsrumpf von oben, Bug rechts
	"hull": ["XX.....", ".XXXX..", "XXXXXXX", "XXXXXXX", ".XXXX..", "XX.....", "......."],
	# Schild
	"shield": ["XXXXXXX", "X.XXX.X", "XXXXXXX", ".XXXXX.", ".XXXXX.", "..XXX..", "...X..."],
	# Ausweichen: Pfeil schräg nach oben
	"evade": ["..XXXXX", "....XXX", "...X.XX", "..X...X", ".X.....", "X......", "......."],
}


static func icon(ci: CanvasItem, pos: Vector2, kind: String, color: Color) -> void:
	var rows: Array = ICONS.get(kind, [])
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "X":
				ci.draw_rect(Rect2(pos + Vector2(x, y), Vector2.ONE), color)


## Bricht Text an Wortgrenzen um, damit er in `width` passt (Zeilenumbrüche im Text bleiben).
static func wrap_text(value: String, width: float, size := FONT_SIZE) -> PackedStringArray:
	var lines := PackedStringArray()
	for para in value.split("\n"):
		var line := ""
		for word in para.split(" ", false):
			var candidate := word if line == "" else line + " " + word
			if line != "" and text_width(candidate, size) > width:
				lines.append(line)
				line = word
			else:
				line = candidate
		lines.append(line)
	return lines


## Schreibt umgebrochenen Text ab `pos` (Grundlinie der ersten Zeile) und liefert die Höhe.
static func paragraph(ci: CanvasItem, pos: Vector2, value: String, width: float, color := COLOR_TEXT, line_h := 10.0, size := FONT_SIZE) -> float:
	var lines := wrap_text(value, width, size)
	for i in lines.size():
		text(ci, pos + Vector2(0, i * line_h), lines[i], color, -1, size)
	return lines.size() * line_h


## Knopf im HUD-Stil mit zentrierter Beschriftung; `active` füllt ihn leicht.
static func button(ci: CanvasItem, rect: Rect2, label: String, color := COLOR_TEXT, active := false) -> void:
	box(ci, rect, color, Color(color, 0.22) if active else Color("#161B2B"))
	var w := text_width(label)
	text(ci, Vector2(rect.position.x + roundf((rect.size.x - w) / 2.0), rect.position.y + roundf(rect.size.y / 2.0 + 3.0)), label, color)


# --- Lexikon-Reiter (hier, damit die Logiktests ohne Autoloads sie prüfen können) ---

const CODEX_TAB_W := 56.0
const CODEX_TABS := 4


## Linke Kante der Lexikon-Reiter in der Titelzeile (rechtsbündig vor ZURÜCK).
static func codex_tabs_x(width: float, count := CODEX_TABS) -> float:
	return width - 8 - count * (CODEX_TAB_W + 2) - 4 - 56


## Passen die Reiter nicht neben den Titel „LEXIKON“ (schmaler Bildschirm, etwa Tablet 4:3)?
static func codex_tabs_need_own_row(width: float) -> bool:
	return codex_tabs_x(width) < 8.0 + text_width(Loc.t("LEXIKON"), 11) + 6.0


## Lexikon-Liste: Zeilen nicht niedriger als CODEX_MIN_ITEM_H, darunter wird geblättert (Pfeile mit
## CODEX_ARROW_H unter der Liste). Einträge je Seite bei `room` Pixeln Höhe für die Liste.
const CODEX_MIN_ITEM_H := 13.0
const CODEX_ARROW_H := 14.0


static func codex_page_size(room: float, count: int) -> int:
	if count * CODEX_MIN_ITEM_H <= room:
		return count
	return maxi(int((room - CODEX_ARROW_H - 2.0) / CODEX_MIN_ITEM_H), 1)


## Erster sichtbarer Eintrag nach dem Blättern um `dir` Seiten (−1 / +1), begrenzt auf die Liste.
static func codex_scroll(first: int, dir: int, room: float, count: int) -> int:
	var per_page := codex_page_size(room, count)
	return clampi(first + dir * per_page, 0, maxi(count - per_page, 0))
