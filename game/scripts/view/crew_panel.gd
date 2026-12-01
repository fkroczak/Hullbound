class_name CrewPanel
extends Control
## Crew-Liste links (wie im Mockup): je Person ein Kasten mit der ganzen Figur (Draufsicht in
## Originalgröße, CrewArt.draw_board_figure: dieselbe Figur wie an Bord, gleich pixelig), Name und Lebensbalken.
## Der Captain trägt einen goldenen Stern, das Porträt zeigt die Spezies (CrewArt).
## Oben rechts im Kasten das Symbol der Tätigkeit (löschen, flicken, reparieren, geheilt werden).
## Antippen wählt die Person aus. Ist `expanded` gesetzt, erscheint direkt unter ihrem Eintrag
## ein Infokasten (Spezies, LP, Erfahrung je System); die Einträge darunter rücken nach unten.
## Reicht der Platz bis `max_height` nicht, liegt der Kasten über den folgenden Einträgen,
## aber nie über dem Schiff.
## Auf schmalen Bildschirmen (`compact`) nur Porträts ohne Namen und ohne Infokasten.

signal crew_selected(member: CrewMember)

const WIDE := Vector2(58, 18)
## Platz für die Figur links im breiten Eintrag; Name und Balken beginnen dahinter.
const FIGURE_W := 20.0
const NARROW := Vector2(24, 26)
const GAP := 2.0
const COLOR_SELECTED := Color("#5DCAA5")
const INFO_LINE := 8.0
## Kurze Namen, damit Name und Erfahrungspunkte in die schmale Spalte passen.
const SKILLS := [
	["cockpit", "Cockpit"], ["waffen", "Waffen"], ["schilde", "Schilde"],  # i18n
	["antrieb", "Antrieb"], ["sensoren", "Sens."], [CrewMember.REPAIR_SKILL, "Repar."],  # i18n
]

var state: ShipState
var selected: CrewMember
var compact := false
## Person, deren Infokasten unter dem Eintrag steht (null = keiner).
var expanded: CrewMember
## Platz nach unten (lokal), den die Liste samt Infokasten höchstens nutzen darf.
var max_height := 1000.0


## Eigene Leute auf dem Gegnerschiff stehen unten in der Liste, markiert und nicht anwählbar.
const COLOR_AWAY := Color("#C7B5F0")
const AWAY_MARK := ">>"


func _count() -> int:
	return state.crew.size() + state.away.size()


func setup(p_state: ShipState) -> void:
	state = p_state
	mouse_filter = Control.MOUSE_FILTER_STOP
	_resize()


func slot() -> Vector2:
	var s := NARROW if compact else WIDE
	if state and _count() > 6:
		s.y = 16.0 if not compact else 17.0  # volle Crew (8) passt noch neben das Schiff
	return s


func info_height() -> float:
	return 4.0 + INFO_LINE * (1 + SKILLS.size()) + 2.0


func _expanded_index() -> int:
	return -1 if compact or expanded == null else state.crew.find(expanded)


## Schiebt der Infokasten die folgenden Einträge nach unten? (Sonst liegt er darüber.)
func _pushes() -> bool:
	return maxi(_count(), 1) * (slot().y + GAP) + info_height() + GAP <= max_height


func entry_y(i: int) -> float:
	var y := i * (slot().y + GAP)
	var e := _expanded_index()
	if e >= 0 and i > e and _pushes():
		y += info_height() + GAP
	return y


func info_rect() -> Rect2:
	var e := _expanded_index()
	if e < 0:
		return Rect2()
	var y := entry_y(e) + slot().y + GAP
	if y + info_height() > max_height:
		y = entry_y(e) - GAP - info_height()  # ganz unten: über den Eintrag
	return Rect2(0, maxf(y, 0.0), slot().x, info_height())


func _wanted_size() -> Vector2:
	var h := maxi(_count(), 1) * (slot().y + GAP)
	if _expanded_index() >= 0:
		h = maxf(h if not _pushes() else h + info_height() + GAP, info_rect().end.y)
	return Vector2(slot().x, h)


func _resize() -> void:
	custom_minimum_size = _wanted_size()
	size = custom_minimum_size


func _process(_delta: float) -> void:
	if state and size != _wanted_size():
		_resize()
	queue_redraw()


func _draw() -> void:
	if not state:
		return
	var s := slot()
	for i in _count():
		var member: CrewMember = state.crew[i] if i < state.crew.size() else state.away[i - state.crew.size()]
		var rect := Rect2(Vector2(0, entry_y(i)), s)
		HudStyle.box(self, rect, COLOR_SELECTED if member == selected else HudStyle.COLOR_EDGE)
		var ratio := member.hp / member.max_hp
		var hp_color := HudStyle.COLOR_OK if ratio > 0.6 else (HudStyle.COLOR_WARN if ratio > 0.3 else HudStyle.COLOR_BAD)
		var choking := state.crew.has(member) and state.is_suffocating(member)
		if choking:
			hp_color = HudStyle.COLOR_AIR  # erstickt: Balken violett wie der Raum
			if fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.3:
				draw_rect(rect.grow(-1), HudStyle.COLOR_AIR, false, 1.0)
		if compact:
			CrewArt.draw_board_figure(self, member, Rect2(rect.position + Vector2(2, 1), Vector2(s.x - 4, s.y - 5)))
			var hp_bar := Rect2(rect.position + Vector2(2, s.y - 4), Vector2(s.x - 4, 2))
			draw_rect(hp_bar, HudStyle.COLOR_OFF)
			draw_rect(Rect2(hp_bar.position, Vector2(roundf(hp_bar.size.x * ratio), 2)), hp_color)
		else:
			CrewArt.draw_board_figure(self, member, Rect2(rect.position + Vector2(1, 1), Vector2(FIGURE_W, s.y - 2)))
			var tx := FIGURE_W + 2.0
			var first := member.display_name.split(" ")[0]
			HudStyle.text(self, rect.position + Vector2(tx, 9), first, HudStyle.COLOR_TEXT, s.x - tx - 2)
			var hp_bar := Rect2(rect.position + Vector2(tx, 12), Vector2(s.x - tx - 3, 3))
			draw_rect(hp_bar, HudStyle.COLOR_OFF)
			draw_rect(Rect2(hp_bar.position, Vector2(roundf(hp_bar.size.x * ratio), 3)), hp_color)
		if member.is_captain():
			HudStyle.star(self, rect.position + Vector2(1, s.y - 7) if not compact else rect.position + Vector2(s.x - 7, s.y - 10))
		ActivityIcons.draw(self, rect.position + Vector2(s.x - 8, 1), member.activity)
		if i >= state.crew.size():
			# Auf dem Gegnerschiff (Teleporter): abgedunkelt, mit Markierung
			draw_rect(rect.grow(-1), Color(HudStyle.COLOR_BG, 0.45))
			draw_rect(rect, COLOR_AWAY, false, 1.0)
			HudStyle.text(self, rect.position + Vector2(s.x - HudStyle.text_width(AWAY_MARK) - 2, s.y - 2), AWAY_MARK, COLOR_AWAY)
	if _expanded_index() >= 0:
		_draw_info(info_rect())


## Infokasten: Spezies und LP, darunter die Erfahrung je System (5 Punkte = Meister).
func _draw_info(rect: Rect2) -> void:
	var m := expanded
	HudStyle.box(self, rect, COLOR_SELECTED)
	# Steg zum Eintrag (meist darüber, ganz unten in der Liste darunter)
	var below := rect.position.y >= entry_y(_expanded_index())
	var stem_y := rect.position.y - GAP if below else rect.end.y
	draw_rect(Rect2(rect.size.x / 2.0 - 3.0, stem_y, 6, GAP), COLOR_SELECTED)
	var y := rect.position.y + 2.0 + INFO_LINE
	var ratio := m.hp / m.max_hp
	var hp_color := HudStyle.COLOR_OK if ratio > 0.6 else (HudStyle.COLOR_WARN if ratio > 0.3 else HudStyle.COLOR_BAD)
	var hp := str(roundi(m.hp))
	var hp_w := HudStyle.text_width(hp)
	HudStyle.text(self, Vector2(3, y), Species.display_name(m.species) + " · " + Species.gender_label(m.gender), Species.tint(m.species).lerp(HudStyle.COLOR_TEXT, 0.3), rect.size.x - hp_w - 8)
	HudStyle.text(self, Vector2(rect.size.x - hp_w - 3, y), hp, hp_color)
	y += 2.0
	draw_line(Vector2(3, y), Vector2(rect.size.x - 3, y), Color(HudStyle.COLOR_EDGE, 0.6))
	var dots_x := rect.size.x - 3.0 - (CrewMember.MAX_EXPERIENCE * 3.0 - 1.0)
	for skill: Array in SKILLS:
		y += INFO_LINE
		var lvl := m.level(skill[0])
		HudStyle.text(self, Vector2(3, y), Loc.t(skill[1]), HudStyle.COLOR_TEXT if lvl > 0 else HudStyle.COLOR_DIM, dots_x - 4)
		for dot in int(CrewMember.MAX_EXPERIENCE):
			draw_rect(Rect2(Vector2(dots_x + dot * 3, y - 4), Vector2(2, 2)), HudStyle.COLOR_GOLD if dot < lvl else HudStyle.COLOR_OFF)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if info_rect().has_point(event.position):
			crew_selected.emit(expanded)  # Kasten antippen = wie Eintrag antippen
			accept_event()
			return
		for i in state.crew.size():
			if event.position.y >= entry_y(i) and event.position.y < entry_y(i) + slot().y + GAP:
				crew_selected.emit(state.crew[i])
				accept_event()
				return
