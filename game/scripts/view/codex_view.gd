class_name CodexView
extends Control
## Lexikon im Hauptmenü: Reiter SCHIFFE, SPEZIES und GESCHICHTE (Story-Fragmente), links die Liste, rechts der gewählte Eintrag
## mit Bild, Werten und Beschreibung. Noch nicht entdeckte Einträge zeigen nur einen Schatten
## und einen Hinweis, wie man sie findet. Passt die Liste nicht auf den Bildschirm (Zeilen nicht
## niedriger als MIN_ITEM_H), blättern Pfeile unter der Liste (oder das Mausrad) um eine Seite.

signal closed
## Zwischensequenz erneut ansehen (Reiter GESCHICHTE, Knopf beim Fragment).
signal cutscene_requested(id: String)

const COLOR_BG := Color("#07080F", 0.95)
const COLOR_TITLE := Color("#FDE6BF")
const COLOR_NAME := Color("#E6EAF0")
const LIST_W := 104.0
const ITEM_H := 16.0
## Niedriger werden Listenzeilen nicht (sonst schwer zu treffen); darunter wird geblättert.
const MIN_ITEM_H := HudStyle.CODEX_MIN_ITEM_H
const ARROW_H := HudStyle.CODEX_ARROW_H
const TAB_W := HudStyle.CODEX_TAB_W

var _tab := Codex.KIND_SHIP
var _selected := {Codex.KIND_SHIP: 0, Codex.KIND_SPECIES: 0, Codex.KIND_STORY: 0, Codex.KIND_TECH: 0}
## Erster sichtbarer Listeneintrag je Reiter (Blättern).
var _scroll := {Codex.KIND_SHIP: 0, Codex.KIND_SPECIES: 0, Codex.KIND_STORY: 0, Codex.KIND_TECH: 0}
var _hits: Array[Dictionary] = []
var _textures := {}  # Pfad -> Texture2D
var _time := 0.0
var _top := 26.0  # Oberkante von Liste und Eintrag (tiefer, wenn die Reiter eine eigene Zeile brauchen)


## Linke Kante der Reiter in der Titelzeile (rechtsbündig vor ZURÜCK).
func _tabs_x(count: int) -> float:
	return HudStyle.codex_tabs_x(size.x, count)


## Passen die vier Reiter nicht mehr neben den Titel „LEXIKON“ (schmaler Bildschirm, etwa
## Tablet 4:3), bekommen sie eine eigene Zeile darunter.
func tabs_need_own_row() -> bool:
	return HudStyle.codex_tabs_need_own_row(size.x)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _ids() -> Array[String]:
	match _tab:
		Codex.KIND_SHIP:
			return Codex.ship_ids()
		Codex.KIND_STORY:
			return Codex.story_ids()
		Codex.KIND_TECH:
			return Codex.tech_ids()
	return Codex.species_ids()


func _draw() -> void:
	_hits.clear()
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	HudStyle.text(self, Vector2(8, 15), Loc.t("LEXIKON"), COLOR_TITLE, -1, 11)
	var count := Codex.count_known()
	var found := Loc.t("Entdeckt: %d / %d") % [count.x, count.y]
	# Reiter (vier: schmaler; die Zählung nur, wenn daneben Platz ist)
	var tabs := [[Codex.KIND_SHIP, "SCHIFFE"], [Codex.KIND_SPECIES, "SPEZIES"], [Codex.KIND_STORY, "GESCHICHTE"], [Codex.KIND_TECH, "TECHNIK"]]  # i18n
	var tw := TAB_W
	var tx := _tabs_x(tabs.size())
	var ty := 4.0
	var top := 26.0  # Beginn von Liste und Eintrag
	if tabs_need_own_row():
		# Schmaler Bildschirm (z. B. Tablet 4:3): Reiter in eine eigene Zeile unter den Titel
		tw = minf(tw, floorf((size.x - 16.0) / tabs.size()) - 2.0)
		tx = 8.0
		ty = 22.0
		top = 42.0
	elif tx - 70 >= HudStyle.text_width(found) + 4:
		HudStyle.text(self, Vector2(70, 14), found, HudStyle.COLOR_DIM)
	_top = top
	for t: Array in tabs:
		var r := Rect2(tx, ty, tw, 16)
		var active: bool = _tab == t[0]
		HudStyle.button(self, r, Loc.t(t[1]), HudStyle.COLOR_SHIELD if active else HudStyle.COLOR_DIM, active)
		_hits.append({"rect": r, "tab": t[0]})
		tx += tw + 2
	var back := Rect2(size.x - 8 - 54, 4, 54, 16)
	HudStyle.button(self, back, Loc.t("ZURÜCK"), HudStyle.COLOR_TEXT)
	_hits.append({"rect": back, "back": true})
	# Liste
	var ids := _ids()
	var sel: int = clampi(_selected[_tab], 0, ids.size() - 1)
	var y := _top
	# Viele Einträge: engere Liste, ab MIN_ITEM_H blättern
	var room := size.y - _top - 4.0
	var item_h := minf(ITEM_H, floorf(room / maxf(ids.size(), 1)))
	var first := 0
	var last := ids.size()
	if item_h < MIN_ITEM_H:
		item_h = MIN_ITEM_H
		var per_page := page_size(ids.size())
		first = clampi(int(_scroll[_tab]), 0, maxi(ids.size() - per_page, 0))
		_scroll[_tab] = first
		last = mini(first + per_page, ids.size())
		_draw_arrows(Rect2(8, size.y - 4.0 - ARROW_H, LIST_W, ARROW_H), first > 0, last < ids.size())
	for i in range(first, last):
		var id := ids[i]
		var known := Codex.is_known(_tab, id)
		var r := Rect2(8, y, LIST_W, item_h - 2)
		var color := HudStyle.COLOR_OK if i == sel else (HudStyle.COLOR_EDGE if known else HudStyle.COLOR_OFF)
		HudStyle.box(self, r, color, Color(color, 0.18) if i == sel else HudStyle.COLOR_BG)
		var label := _name(id) if known else "? ? ?"
		HudStyle.text(self, r.position + Vector2(5, roundf(r.size.y / 2.0 + 3.0)), label, COLOR_NAME if known else HudStyle.COLOR_DIM, r.size.x - 8)
		_hits.append({"rect": r, "index": i})
		y += item_h
	# Eintrag
	var panel := Rect2(8 + LIST_W + 6, _top, size.x - (8 + LIST_W + 6) - 8, size.y - _top - 8)
	HudStyle.box(self, panel, HudStyle.COLOR_EDGE)
	if ids.is_empty():
		return
	var id := ids[sel]
	if _tab == Codex.KIND_SHIP:
		_draw_ship(panel, id, Codex.is_known(_tab, id))
	elif _tab == Codex.KIND_STORY:
		_draw_story(panel, id, Codex.is_known(_tab, id))
	elif _tab == Codex.KIND_TECH:
		_draw_tech(panel, id, Codex.is_known(_tab, id))
	else:
		_draw_species(panel, id, Codex.is_known(_tab, id))


func _name(id: String) -> String:
	match _tab:
		Codex.KIND_SHIP:
			return Loc.t(str(Codex.ship(id).get("name", id)))
		Codex.KIND_STORY:
			return Loc.t(str(Codex.story(id).get("title", id)))
		Codex.KIND_TECH:
			return Loc.t(str(Codex.tech(id).get("name", id)))
	return Species.display_name(id)


## Einträge je Seite, wenn geblättert werden muss (Platz unter der Liste für die Pfeile).
func page_size(count: int) -> int:
	return HudStyle.codex_page_size(size.y - _top - 4.0, count)


## Pfeile zum Blättern unter der Liste (grau, wenn es in die Richtung nicht weitergeht).
func _draw_arrows(area: Rect2, up: bool, down: bool) -> void:
	var w := floorf((area.size.x - 2.0) / 2.0)
	for b: Array in [[Rect2(area.position, Vector2(w, area.size.y)), up, -1],
			[Rect2(area.position + Vector2(w + 2.0, 0), Vector2(w, area.size.y)), down, 1]]:
		var color := HudStyle.COLOR_SHIELD if b[1] else HudStyle.COLOR_OFF
		HudStyle.button(self, b[0], "", color)
		var c: Vector2 = (b[0] as Rect2).get_center().round()
		var d := float(b[2]) * 3.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -d), c + Vector2(4, -d), c + Vector2(0, d)]), color)
		if b[1]:
			_hits.append({"rect": b[0], "scroll": b[2]})


## Blättert die Liste um eine Seite (dir −1 / +1).
func scroll_page(dir: int) -> void:
	_scroll[_tab] = HudStyle.codex_scroll(int(_scroll[_tab]), dir, size.y - _top - 4.0, _ids().size())
	queue_redraw()


## Story-Fragment: Kapitel, Titel, Text; unbekannt nur der Hinweis, wie man es findet.
func _draw_story(panel: Rect2, id: String, known: bool) -> void:
	var d := Codex.story(id)
	var x := panel.position.x + 8
	var w := panel.size.x - 16
	var y := panel.position.y + 14
	HudStyle.text(self, Vector2(x, y), Loc.t(str(d.get("chapter", ""))).to_upper(), HudStyle.COLOR_GOLD)
	y += 13
	if not known:
		HudStyle.text(self, Vector2(x, y), Loc.t("Noch nicht entdeckt"), HudStyle.COLOR_DIM)
		HudStyle.paragraph(self, Vector2(x, y + 12), Loc.t(str(d.get("hint", ""))), w, HudStyle.COLOR_DIM)
		return
	HudStyle.text(self, Vector2(x, y), Loc.t(str(d.get("title", id))), COLOR_TITLE, -1, 11)
	y += 14
	HudStyle.paragraph(self, Vector2(x, y), Loc.t(str(d.get("text", ""))), w, HudStyle.COLOR_TEXT)
	var scene := Cutscenes.for_story(id)
	if scene != "":
		var label := Loc.t("SZENE ANSEHEN")
		var bw := HudStyle.text_width(label) + 14.0
		var r := Rect2(panel.end.x - 6 - bw, panel.end.y - 6 - 15, bw, 15)
		HudStyle.button(self, r, label, HudStyle.COLOR_GOLD)
		_hits.append({"rect": r, "cutscene": scene})


## Spielmechanik: Symbol, Name und Erklärung (unbekannt: nur der Hinweis, wie man sie freischaltet).
func _draw_tech(panel: Rect2, id: String, known: bool) -> void:
	var d := Codex.tech(id)
	var x := panel.position.x + 8
	var w := panel.size.x - 16
	var y := panel.position.y + 14
	var icon := str(d.get("icon", ""))
	if icon != "" and known:
		SystemIcons.draw(self, Vector2(x + 6, y - 4), icon)
	var tx := x + (16 if icon != "" and known else 0)
	if not known:
		HudStyle.text(self, Vector2(x, y), Loc.t("Noch nicht entdeckt"), HudStyle.COLOR_DIM)
		HudStyle.paragraph(self, Vector2(x, y + 12), Loc.t(str(d.get("hint", ""))), w, HudStyle.COLOR_DIM)
		return
	HudStyle.text(self, Vector2(tx, y), Loc.t(str(d.get("name", id))), COLOR_TITLE, -1, 11)
	HudStyle.paragraph(self, Vector2(x, y + 16), Loc.t(str(d.get("text", ""))), w, HudStyle.COLOR_TEXT)


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) if path != "" and ResourceLoader.exists(path) else null
	return _textures[path]


## Bild oben im Eintrag: ganzzahlig skaliert (Pixel bleiben scharf), höchstens `max_h` hoch.
func _draw_picture(tex: Texture2D, area: Rect2, tint: Color) -> void:
	if tex == null:
		return
	var tex_size := tex.get_size()
	var s := floorf(minf(area.size.x / tex_size.x, area.size.y / tex_size.y))
	var draw_size: Vector2
	if s >= 1.0:
		draw_size = tex_size * s
	else:
		# Größer als der Platz: halbe Größe (bleibt bei 5-facher Anzeige noch sauber)
		draw_size = tex_size * 0.5
	var pos := (area.position + (area.size - draw_size) / 2.0).floor()
	draw_texture_rect(tex, Rect2(pos, draw_size), false, tint)


func _draw_ship(panel: Rect2, id: String, known: bool) -> void:
	var d := Codex.ship(id)
	var x := panel.position.x + 8
	var w := panel.size.x - 16
	var pic := Rect2(panel.position + Vector2(4, 4), Vector2(panel.size.x - 8, 82))
	var tint := Color(str(d.get("tint", "#ffffff"))) if known else Color(0.05, 0.06, 0.1, 1.0)
	_draw_picture(_texture(str(d.get("sprite", ""))), pic, tint)
	var y := pic.end.y + 10
	if not known:
		HudStyle.text(self, Vector2(x, y), Loc.t("Noch nicht entdeckt"), HudStyle.COLOR_DIM)
		HudStyle.paragraph(self, Vector2(x, y + 12), Loc.t("Kämpfe gegen dieses Schiff, um es ins Lexikon aufzunehmen."), w, HudStyle.COLOR_DIM)
		return
	HudStyle.text(self, Vector2(x, y), Loc.t(str(d.get("name", id))), COLOR_TITLE, -1, 11)
	var role := Loc.t(str(d.get("role", "")))
	if role != "":
		HudStyle.text(self, Vector2(panel.end.x - 8 - HudStyle.text_width(role), y), role, HudStyle.COLOR_GOLD)
	y += 11
	var weapons: Array[String] = []
	for wid: String in d.get("weapons", []):
		weapons.append(Loc.t(Weapon.create(wid).display_name) if Weapon.known(wid) else wid)
	var stats := Loc.t("Hülle %d · Reaktor %d · Räume %d") % [int(d.get("hull", 0)), int(d.get("reactor", 0)), (d.get("rooms", []) as Array).size()]
	HudStyle.text(self, Vector2(x, y), stats, HudStyle.COLOR_SHIELD, w)
	y += 10
	HudStyle.text(self, Vector2(x, y), Loc.t("Waffen: ") + ", ".join(weapons), HudStyle.COLOR_FUEL, w)
	y += 12
	HudStyle.paragraph(self, Vector2(x, y), Loc.t(str(d.get("description", ""))), w, HudStyle.COLOR_TEXT)


func _draw_species(panel: Rect2, id: String, known: bool) -> void:
	var d := Species.data(id)
	var x := panel.position.x + 8
	# Figur dreifach vergrößert, langsam im Kreis drehend (unten, rechts, oben, links)
	var frame: int = [0, 3, 1, 2][int(_time * 1.5) % 4]
	var pic := Rect2(panel.position + Vector2(8, 8), Vector2(48, 48))
	draw_rect(pic, Color("#20263A"))
	var shade := Color.WHITE if known else Color(0.05, 0.06, 0.1, 1.0)
	draw_texture_rect_region(CrewArt.sheet(id), Rect2(pic.position, Vector2(48, 48)), Rect2(frame * 16, 0, 16, 16), shade)
	var tx := pic.end.x + 8
	var tw := panel.end.x - 8 - tx
	var y := pic.position.y + 10
	if not known:
		HudStyle.text(self, Vector2(tx, y), Loc.t("Noch nicht entdeckt"), HudStyle.COLOR_DIM)
		HudStyle.paragraph(self, Vector2(tx, y + 12), Loc.t("Nimm jemanden dieser Spezies in deine Crew auf, zum Beispiel über Ereignisse oder Händler."), tw, HudStyle.COLOR_DIM)
		return
	HudStyle.text(self, Vector2(tx, y), Species.display_name(id), COLOR_TITLE, -1, 11)
	y += 12
	var stats := [
		[Loc.t("LP"), str(int(d.get("hp", 100)))],
		[Loc.t("Tempo"), "%d %%" % roundi(float(d.get("speed", 1.0)) * 100.0)],
		[Loc.t("Reparatur"), "%d %%" % roundi(float(d.get("repair", 1.0)) * 100.0)],
	]
	var sx := tx
	for s: Array in stats:
		HudStyle.text(self, Vector2(sx, y), s[0], HudStyle.COLOR_DIM)
		HudStyle.text(self, Vector2(sx + HudStyle.text_width(s[0]) + 3, y), s[1], HudStyle.COLOR_OK)
		sx += HudStyle.text_width(s[0] + s[1]) + 14
	y += 10
	var extras: Array[String] = []
	if not d.get("breathes", true):
		extras.append(Loc.t("atmet nicht"))
	if float(d.get("fire", 1.0)) <= 0.0:
		extras.append(Loc.t("feuerfest"))
	for b: String in d.get("bonus", []):
		extras.append("+15 % " + SystemInfo.display_name(b))
	if not extras.is_empty():
		HudStyle.text(self, Vector2(tx, y), " · ".join(extras), HudStyle.COLOR_SHIELD, tw)
	y = pic.end.y + 12
	var w := panel.size.x - 16
	for t: String in Species.traits(id):
		HudStyle.text(self, Vector2(x, y), "· " + t, HudStyle.COLOR_GOLD, w)
		y += 10
	y += 4
	HudStyle.paragraph(self, Vector2(x, y), Loc.t(str(d.get("lore", ""))), w, HudStyle.COLOR_TEXT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		accept_event()
		scroll_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	for hit in _hits:
		if not (hit.rect as Rect2).grow(1).has_point(event.position):
			continue
		Sfx.play("ui_click")
		if hit.has("back"):
			visible = false
			closed.emit()
		elif hit.has("tab"):
			_tab = hit.tab
		elif hit.has("scroll"):
			scroll_page(int(hit.scroll))
		elif hit.has("index"):
			_selected[_tab] = hit.index
		elif hit.has("cutscene"):
			cutscene_requested.emit(str(hit.cutscene))
		queue_redraw()
		return


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		visible = false
		closed.emit()
		get_viewport().set_input_as_handled()
