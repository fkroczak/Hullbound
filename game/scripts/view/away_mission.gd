class_name AwayMission
extends Control
## Außeneinsatz im Run: eine Stufe einer Planeten-Ereigniskette als begehbare Karte
## (RunState.away, Karte aus Bausteinen per Seed). Erst wählt der Spieler bis zu MAX_TEAM Leute,
## dann läuft das Team wie im Prolog (Figur antippen, Ziel antippen; Pause mit Knopf oder Leertaste).
##
## Ziel: die Fundstelle (bzw. die Person) erreichen, danach zurück zum Landeplatz. Anders als im
## Prolog kann man hier sterben. ZURÜCK beendet den Einsatz sofort (das Shuttle holt alle ab):
## mit geborgenem Fund als Erfolg, sonst als Abbruch. Auf der Karte liegende Fundstücke (Kisten)
## bringen Rohstoffe. Am Ende meldet `finished` die Lebenspunkte des Teams (Name -> LP, 0 = tot).
##
## Das Team sind Kopien der Bordcrew (gleicher Name, Spezies, LP); das Schiff steht so lange.

signal finished(success: bool, hp: Dictionary, found: int)

const MAX_TEAM := 3
const TOP := 34.0
const CHIP := Vector2(62, 15)
const DRAG := 6.0
const COLOR_TITLE := Color("#FDE6BF")

var run: RunState
var planet: PlanetState
var view: PlanetView
var pause_button: PauseButton
var land_button: HudButton
var back_button: HudButton
## "team" (Auswahl) oder "walk" (auf der Karte)
var phase := "team"
## Indizes in run.ship.crew
var team: Array[int] = []
var got_goal := false
var _team_members: Array[CrewMember] = []
var _found := 0
var _paused := false
var _done := false
var _time := 0.0
var _hint := ""
var _hint_time := 0.0
var _chips: Array[Dictionary] = []  # {rect, index}
var _pan := 0.0
var _panning := false
var _press := Vector2.ZERO
var _pressing := false
var _dragging := false


func setup(p_run: RunState) -> void:
	run = p_run
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in mini(MAX_TEAM, run.ship.crew.size()):
		team.append(i)
	land_button = _button("LANDEN", HudStyle.COLOR_OK)  # i18n
	land_button.pressed.connect(_land)
	back_button = _button("ZURÜCK", HudStyle.COLOR_WARN)  # i18n
	back_button.pressed.connect(_back)
	pause_button = PauseButton.new()
	pause_button.auto_pause = false
	pause_button.visible = false
	add_child(pause_button)
	pause_button.toggled_pause.connect(func() -> void:
		_paused = not _paused
		Sfx.play("ui_click"))
	pause_button.toggled_auto.connect(func() -> void: pass)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _button(text: String, accent: Color) -> HudButton:
	var b := HudButton.new()
	b.label = text
	b.accent = accent
	add_child(b)
	return b


func _layout() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	land_button.size = Vector2(70, 18)
	back_button.size = Vector2(70, 18)
	pause_button.size = Vector2(22, 18)
	pause_button.position = Vector2(size.x - 26, 4)
	if phase == "team":
		land_button.position = Vector2(size.x - 78, size.y - 24)
		back_button.position = Vector2(8, size.y - 24)
	else:
		back_button.position = Vector2(size.x - 104, 4)
	_place_view()


func _place_view() -> void:
	if not view:
		return
	var map := view.get_size()
	var x := roundf((size.x - map.x) / 2.0)
	if map.x > size.x - 4.0:
		x = clampf(2.0 - _pan, size.x - map.x - 2.0, 2.0)
	view.position = Vector2(x, maxf(TOP, size.y - map.y - 2.0)).floor()


# --- Auswahl ---


func _toggle(index: int) -> void:
	if team.has(index):
		if team.size() > 1:
			team.erase(index)
			Sfx.play("ui_click")
		else:
			Sfx.play("ui_deny")
	elif team.size() < MAX_TEAM:
		team.append(index)
		Sfx.play("crew_select")
	else:
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Höchstens %d Leute im Außenteam") % MAX_TEAM)


func _land() -> void:
	if phase != "team" or team.is_empty():
		return
	Sfx.play("dialog_choice")
	planet = run.away_planet()
	team.sort()
	for i in team:
		var m: CrewMember = run.ship.crew[i]
		var copy := CrewMember.new(m.display_name, m.species, Vector2i.ZERO)
		copy.role = m.role
		copy.max_hp = m.max_hp
		copy.hp = m.hp
		copy.experience = m.experience.duplicate()
		copy.speed = m.speed
		planet.add_crew(copy)
		_team_members.append(copy)
	view = PlanetView.new()
	add_child(view)
	move_child(view, 0)
	view.setup(planet)
	phase = "walk"
	land_button.visible = false
	pause_button.visible = true
	_pan = 0.0
	_layout()
	_show_hint(Loc.t("Ziel rechts erreichen, dann zurück zum Landeplatz"), 4.0)


# --- Einsatz ---


func _back() -> void:
	if phase == "team":
		_finish(false)
		return
	_finish(got_goal)


func _finish(success: bool) -> void:
	if _done:
		return
	_done = true
	var hp := {}
	for m in _team_members:
		hp[m.display_name] = 0.0 if planet != null and planet.lost.has(m) else maxf(m.hp, 0.0)
	Sfx.play("ui_click")
	finished.emit(success, hp, _found)


func _goal_key() -> String:
	return "fund" if planet.targets.has("fund") else "person"


func _process(delta: float) -> void:
	_time += delta
	_hint_time = maxf(_hint_time - delta, 0.0)
	if phase == "walk" and not _done:
		pause_button.paused = _paused
		if not _paused:
			_step(delta)
		_follow(delta)
	queue_redraw()


func _step(delta: float) -> void:
	var before := planet.crew.size()
	planet.update(delta)
	_found += planet.take_found().size()
	if planet.crew.size() < before:
		Sfx.play("crew_died")
		for m in planet.lost:
			if view.selected == m:
				view.select(null)
		_show_hint(Loc.t("%s ist gestorben") % planet.lost.back().display_name, 3.0)
	if planet.crew.is_empty():
		_finish(false)
		return
	if not got_goal and planet.someone_near(_goal_key()):
		got_goal = true
		view.fund_taken = _goal_key() == "fund"
		Sfx.play("reward")
		_show_hint(Loc.t("Geborgen! Alle zurück zum Landeplatz (oder ZURÜCK)"), 4.0)
	if got_goal and planet.all_aboard():
		_finish(true)


## Auf schmalen Bildschirmen folgt die Karte der gewählten Figur (sonst dem Team).
func _follow(delta: float) -> void:
	var map_w := view.get_size().x
	if map_w <= size.x - 4.0 or _dragging:
		_place_view()
		return
	var focus := 0.0
	var lead: CrewMember = view.selected if view.selected else view.last_order
	if lead and planet.crew.has(lead):
		focus = lead.tile_position().x
	elif not planet.crew.is_empty():
		for m in planet.crew:
			focus += m.tile_position().x
		focus /= planet.crew.size()
	var target := clampf(focus * PlanetState.TILE - size.x / 2.0, 0.0, map_w - size.x + 4.0)
	var on_screen := focus * PlanetState.TILE - _pan
	if on_screen < size.x * 0.3 or on_screen > size.x * 0.7:
		_panning = true  # Figur nähert sich dem Rand: Karte nachziehen, bis sie wieder mittig ist
	if _panning:
		_pan = move_toward(_pan, target, delta * 160.0)
		_panning = absf(_pan - target) > 1.0
	_place_view()


func _show_hint(text: String, seconds := 2.5) -> void:
	_hint = text
	_hint_time = seconds


func _draw() -> void:
	_chips.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#07080F"))
	var title := Loc.t("AUSSENTEAM · %s") % Loc.t(str(run.away.get("title", "")))
	HudStyle.text(self, Vector2(4, 12), title, COLOR_TITLE, size.x - 120)
	if phase == "team":
		_draw_team()
	else:
		_draw_walk_hud()
	if _hint_time > 0.0:
		var w := HudStyle.text_width(_hint) + 12
		var r := Rect2(roundf((size.x - w) / 2.0), size.y - 20 if phase == "walk" else size.y - 44, w, 15)
		HudStyle.box(self, r, HudStyle.COLOR_SHIELD)
		HudStyle.text(self, r.position + Vector2(6, 11), _hint, HudStyle.COLOR_TEXT)


func _draw_team() -> void:
	HudStyle.text(self, Vector2(8, 30), Loc.t("Wer geht hinunter? Bis zu %d Leute antippen.") % MAX_TEAM, HudStyle.COLOR_TEXT, size.x - 16)
	HudStyle.text(self, Vector2(8, 42), Loc.t("Auf dem Planeten kann man sterben. Wer nicht atmet, übersteht Giftgas."), HudStyle.COLOR_DIM, size.x - 16)
	var cols := maxi(int((size.x - 16) / 122.0), 1)
	for i in run.ship.crew.size():
		var m: CrewMember = run.ship.crew[i]
		var r := Rect2(8 + (i % cols) * 122, 52 + (i / cols) * 22, 118, 19)
		var on := team.has(i)
		HudStyle.box(self, r, HudStyle.COLOR_OK if on else HudStyle.COLOR_EDGE, Color(HudStyle.COLOR_OK, 0.18) if on else HudStyle.COLOR_BG)
		HudStyle.text(self, r.position + Vector2(4, 9), m.display_name, HudStyle.COLOR_TEXT, 72)
		HudStyle.text(self, r.position + Vector2(78, 9), Species.display_name(m.species), HudStyle.COLOR_DIM, 38)
		var ratio := m.hp / m.max_hp
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 5), Vector2(r.size.x - 6, 2)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 5), Vector2(roundf((r.size.x - 6) * ratio), 2)), _hp_color(ratio))
		if m.is_captain():
			HudStyle.star(self, r.position + Vector2(r.size.x - 6, 5))
		_chips.append({"rect": r, "index": i})


func _draw_walk_hud() -> void:
	var x := 4.0
	for m in _team_members:
		var dead := planet.lost.has(m)
		var r := Rect2(x, 17, CHIP.x, CHIP.y)
		var sel := m == view.selected
		HudStyle.box(self, r, HudStyle.COLOR_OK if sel else (HudStyle.COLOR_BAD if dead else HudStyle.COLOR_EDGE), Color(HudStyle.COLOR_OK, 0.18) if sel else HudStyle.COLOR_BG)
		HudStyle.text(self, r.position + Vector2(4, 9), m.display_name.get_slice(" ", 0), HudStyle.COLOR_DIM if dead else HudStyle.COLOR_TEXT, CHIP.x - 8)
		var ratio := 0.0 if dead else m.hp / m.max_hp
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2(r.size.x - 6, 2)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2(roundf((r.size.x - 6) * ratio), 2)), _hp_color(ratio))
		if not dead:
			_chips.append({"rect": r, "member": m})
		x += CHIP.x + 4
	var goal := Loc.t("Geborgen: zurück zum Schiff") if got_goal else Loc.t("Ziel: Fundstelle rechts")
	if _found > 0:
		goal += " · " + Loc.t("Kisten: %d") % _found
	var room := size.x - x - 110.0
	if HudStyle.text_width(goal) <= room:
		HudStyle.text(self, Vector2(x + 4, 27), goal, HudStyle.COLOR_OK if got_goal else HudStyle.COLOR_WARN, room)
	else:
		HudStyle.text(self, Vector2(4, 42), goal, HudStyle.COLOR_OK if got_goal else HudStyle.COLOR_WARN, size.x - 8)
	if view and planet.targets.has(_goal_key()) and not got_goal:
		var t: Vector2i = planet.targets[_goal_key()]
		var c := view.position + Vector2(t * PlanetState.TILE) + Vector2(7, -4)
		var bob := roundf(sin(_time * 4.0) * 1.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -6 + bob), c + Vector2(4, -6 + bob), c + Vector2(0, bob)]), HudStyle.COLOR_WARN)


static func _hp_color(ratio: float) -> Color:
	return HudStyle.COLOR_OK if ratio > 0.6 else (HudStyle.COLOR_WARN if ratio > 0.3 else HudStyle.COLOR_BAD)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	accept_event()
	var pos: Vector2 = event.position
	if event is InputEventMouseMotion:
		if _pressing and phase == "walk" and view.get_size().x > size.x - 4.0:
			if _dragging or pos.distance_to(_press) > DRAG:
				_dragging = true
				_pan = clampf(_pan - (event as InputEventMouseMotion).relative.x, 0.0, view.get_size().x - size.x + 4.0)
				_place_view()
		return
	var mb := event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and view:
		view.select(null)
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_pressing = true
		_dragging = false
		_press = pos
		return
	_pressing = false
	if _dragging:
		_dragging = false
		return
	for c in _chips:
		if (c.rect as Rect2).grow(1).has_point(pos):
			if c.has("index"):
				_toggle(int(c.index))
			else:
				Sfx.play("crew_select")
				view.select(null if view.selected == c.member else c.member)
			return
	if phase == "walk" and view:
		var local := pos - view.position
		if Rect2(Vector2.ZERO, view.get_size()).grow(4).has_point(local):
			view.tap(local)


func _unhandled_key_input(event: InputEvent) -> void:
	if phase == "walk" and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_paused = not _paused
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
