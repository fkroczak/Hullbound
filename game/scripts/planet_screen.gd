extends Control
## Prolog, Teil 1: Außenteam auf Keth-4. Die begehbare Planetenkarte (PlanetState/PlanetView) mit
## den Prolog-Hinweisen (TutorialCoach mit eigenen Schritten). Gelernt wird, was auch an Bord gilt:
## Figur wählen und laufen lassen, Pause, Brand löschen, Luke aufbrechen, Leck flicken, heilen.
## Danach übergibt Ssael Varen den Datenkristall, ein Näherungsalarm startet einen Countdown, und
## zurück am Landeplatz geht es an Bord weiter (Game.start_prolog_ship).
##
## Nichts wird gespeichert. BEENDEN oder Zurück/Escape führt ins Hauptmenü.

const TOP := 46.0
## Sekunden vom Näherungsalarm bis der Späher da ist. Läuft er ab, geht es trotzdem weiter
## (der Prolog kann nicht scheitern), nur mit Warnung.
const ALARM_TIME := 75.0
const CREW := [["Mara Voss", true], ["Jonas Reil", false], ["Ilka Brandt", false]]
const CHIP := Vector2(62, 15)
const COLOR_TITLE := Color("#FDE6BF")

## id, Überschrift, Text, info (nur WEITER), at ("right" oder "left")
const STEPS := [
	["signal", "Notsignal auf Keth-4", "Ein schwaches Notsignal, drei Kilometer östlich. Mara Voss, Jonas Reil und Ilka Brandt gehen hinaus. Die Luft hier ist atembar, das grüne Gas nicht.", true, "right"],  # i18n
	["select", "Crew auswählen", "Tippe eine Figur an (oder oben links ihren Namen). Der Stern markiert den Captain.", false, "right"],  # i18n
	["move", "Crew bewegen", "Tippe jetzt eine Stelle an: Die Figur läuft dorthin. Mit ausgewählter Figur gilt jeder Tipp als Laufbefehl, wie an Bord.", false, "right"],  # i18n
	["pause", "Pause", "Tippe den Pause-Knopf oben rechts (oder Leertaste). In der Pause gibst du in Ruhe Befehle.", false, "left"],  # i18n
	["unpause", "Weiter geht's", "Nochmal antippen, dann läuft die Zeit weiter. An Bord funktioniert die Pause genauso, auch mitten im Kampf.", false, "left"],  # i18n
	["gas", "Giftgas", "Das grüne Feld ist giftig: Wer atmet, verliert dort Lebenspunkte. Unten herum ist der Weg länger, aber sicher. Oben liegt etwas im Staub.", true, "right"],  # i18n
	["reach", "Zur Kapsel", "Bring das Team zur Rettungskapsel rechts. Eine Figur wählen, Ziel antippen, dann die nächste.", false, "left"],  # i18n
	["fire", "Brand löschen", "Vor der Luke brennt es. Stell eine Figur direkt neben die Flammen: Sie löscht, wie an Bord. Wer im Feuer steht, verbrennt sich.", false, "left"],  # i18n
	["door", "Luke aufbrechen", "Die Luke klemmt. Schick jemanden direkt davor: Die Figur bricht sie auf. Das dauert ein paar Sekunden.", false, "left"],  # i18n
	["breach", "Leck flicken", "In der Kapsel ist kaum Luft (rosa), ein Riss im Boden saugt sie ab. Stell jemanden auf das Leck: Die Figur flickt es, danach strömt Luft durch die Luke nach.", false, "left"],  # i18n
	["person", "Die Überlebende", "Hinter dem Leck liegt jemand und bewegt sich kaum. Geh zu ihr.", false, "left"],  # i18n
	["ssael1", "Ssael Varen", "»Ihr … seid keine Jäger. Gut.« Eine Veyari, kaum noch Atem. »Ssael Varen. Xenophysik. Ich habe ihren Antrieb vermessen. Den Faltkern. Er springt nicht durch den Raum. Er faltet Welten übereinander.«", true, "left"],  # i18n
	["ssael2", "Ssael Varen", "»Bei jedem Sprung stirbt eine davon. Die Flotte weiß es. Und nicht nur die Flotte.« Sie drückt Mara einen warmen, pulsierenden Kristall in die Hand. »Hier ist alles drauf. Auch Namen.«", true, "left"],  # i18n
	["ssael3", "Ssael Varen", "»Bringt ihn nach Haven Prime. Zum Konkordat der Spezies. Alle sollen es wissen. Niemand darf ihn allein besitzen … auch nicht ihr.« Dann ist sie still.", true, "left"],  # i18n
	["alarm", "Näherungsalarm!", "Funk vom Schiff: Jäger-Signatur im Orbit, Kurs auf die Kapsel. Abgefangen: »Späher Drei an Fregatte. Fremder Frachter am Boden.« – »Freigabe erteilt. Keine Zeugen.«", true, "right"],  # i18n
	["heal", "Verletzt?", "Am Landeplatz steht eine Medkit-Station (weißes Kreuz). Wer darauf steht, heilt wie in der Medbay an Bord. Aber zuerst: zurück, schnell!", true, "right"],  # i18n
	["back", "Zurück zum Schiff", "Alle drei zurück zum Landeplatz, bevor der Späher landet! Der Countdown steht oben.", false, "right"],  # i18n
]
## Story-Fragmente, die die Übergabe freischaltet (Lexikon, Reiter GESCHICHTE).
const HANDOVER_STORY := ["kristall", "ssael", "faltkern", "konkordat"]

var planet: PlanetState
var view: PlanetView
var coach: TutorialCoach
var pause_button: PauseButton
var _manual_pause := false
var _time := 0.0
var _chips: Array[Dictionary] = []  # {rect, member}
var _hint := ""
var _hint_time := 0.0
var _alarm_warned := false
var _leaving := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.tutorial = true
	planet = PlanetState.load_json(Game.PROLOG_MAP)
	planet.protected = true
	planet.hurt_scale = PlanetState.PROLOG_HURT_SCALE
	planet.calm = true
	for c: Array in CREW:
		var m := CrewMember.new(c[0], "mensch", Vector2i.ZERO)
		if c[1]:
			m.role = CrewMember.ROLE_CAPTAIN
		planet.add_crew(m)
	view = PlanetView.new()
	add_child(view)
	view.setup(planet)
	pause_button = PauseButton.new()
	pause_button.auto_pause = false
	add_child(pause_button)
	pause_button.toggled_pause.connect(func() -> void:
		_manual_pause = not _manual_pause
		Sfx.play("ui_click"))
	pause_button.toggled_auto.connect(func() -> void: pass)
	coach = TutorialCoach.new()
	coach.steps = STEPS
	coach.check = _step_done
	coach.focus = _step_focus
	coach.allowed = _step_allowed
	coach.quit_action = func() -> void: Game.end_tutorial()
	coach.last_action = _to_ship
	coach.step_started.connect(_on_step)
	coach.finished.connect(_to_ship)
	add_child(coach)
	get_viewport().size_changed.connect(_layout)
	_layout()
	Music.situation("ereignis")
	Sfx.play("distress")
	coach.start()


func _layout() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var map_size := view.get_size()
	view.position = Vector2(roundf((size.x - map_size.x) / 2.0), maxf(TOP, size.y - map_size.y - 2.0)).floor()
	pause_button.position = Vector2(size.x - 26, 4)
	pause_button.size = Vector2(22, 18)
	coach.position = Vector2.ZERO
	coach.size = size
	coach.left_x = 4.0
	coach.top_y = 34.0  # unter den Crew-Namen


func is_paused() -> bool:
	return _manual_pause or coach.wants_pause()


func _process(delta: float) -> void:
	_time += delta
	pause_button.paused = is_paused()
	if not is_paused() and not _leaving:
		planet.update(delta)
		for id in planet.take_found():
			_found(id)
		if planet.alarm == 0.0 and not _alarm_warned:
			_alarm_warned = true
			Sfx.play("alarm")
			_show_hint(Loc.t("Der Späher ist da! Schnell an Bord!"), 4.0)
	_hint_time = maxf(_hint_time - delta, 0.0)
	queue_redraw()


func _show_hint(text: String, seconds := 3.0) -> void:
	_hint = text
	_hint_time = seconds


## Fundstück aufgehoben: Logbuch ins Lexikon.
func _found(id: String) -> void:
	Sfx.play("dialog_open")
	var title := Loc.t(str(Codex.story(id).get("title", id)))
	Codex.discover(Codex.KIND_STORY, id)
	_show_hint(Loc.t("Fundstück: %s (im Lexikon unter GESCHICHTE)") % title, 4.0)


func _step_done(id: String) -> bool:
	match id:
		"select":
			return view.selected != null
		"move":
			return view.last_order != null
		"pause":
			return is_paused()
		"unpause":
			return not is_paused()
		"reach":
			for m in planet.crew:
				if m.tile.x >= 17:
					return true
		"fire":
			return planet.fires.is_empty()
		"door":
			return planet.doors.is_empty()
		"breach":
			return planet.breaches.is_empty() and planet.has_air()
		"person":
			return planet.someone_near("person")
		"back":
			return planet.all_aboard()
	return false


func _step_focus(id: String) -> Rect2:
	match id:
		"select":
			if not _chips.is_empty():
				return Rect2(_chips[0].rect.position, Vector2(CHIP.x * _chips.size() + 4 * (_chips.size() - 1), CHIP.y))
		"pause", "unpause":
			return Rect2(pause_button.position, pause_button.size)
		"fire":
			for t: Vector2i in planet.fires:
				return _tile_rect(t)
		"door":
			for t: Vector2i in planet.doors:
				return _tile_rect(t)
		"breach":
			for t: Vector2i in planet.breaches:
				return _tile_rect(t)
		"person":
			return _tile_rect(planet.targets["person"])
		"heal":
			if not planet.medkits.is_empty():
				return _tile_rect(planet.medkits[0])
		"back":
			var r := Rect2()
			for t in planet.ship_tiles:
				r = _tile_rect(t) if not r.has_area() else r.merge(_tile_rect(t))
			return r
	return Rect2()


## Was in einem Schritt antippbar ist (der Rest ist gesperrt und abgedunkelt). Für Laufbefehle:
## Crew (Namen oben und Figuren) und das Ziel samt Nachbarkacheln. null = nur der Rahmen.
func _step_allowed(id: String) -> Variant:
	match id:
		"select":
			return _crew_rects()
		"move", "reach":
			# „reach“: ganze Karte, damit man das Team in Etappen um das Gas herumführen kann
			return _crew_rects() + [Rect2(view.position, view.get_size())]
		"fire", "door", "breach", "person":
			var r := _step_focus(id)
			return _crew_rects() + ([r.grow(PlanetState.TILE)] if r.has_area() else [Rect2(view.position, view.get_size())])
		"back":
			var out := _crew_rects()
			for t in planet.ship_tiles:
				out.append(_tile_rect(t).grow(PlanetState.TILE))
			for t in planet.medkits:
				out.append(_tile_rect(t))
			return out
	return null


## Crew-Namen oben und die Figuren auf der Karte.
func _crew_rects() -> Array:
	var out: Array = []
	for c in _chips:
		out.append((c.rect as Rect2).grow(1))
	for m in planet.crew:
		out.append(Rect2(view.position + m.tile_position() * PlanetState.TILE, Vector2(PlanetState.TILE, PlanetState.TILE)).grow(2))
	return out


func _tile_rect(t: Vector2i) -> Rect2:
	return Rect2(view.position + Vector2(t * PlanetState.TILE), Vector2(PlanetState.TILE, PlanetState.TILE))


func _on_step(id: String) -> void:
	match id:
		"ssael3":
			view.person_has_crystal = false
			for story: String in HANDOVER_STORY:
				Codex.discover(Codex.KIND_STORY, story)
		"alarm":
			view.person_alive = false
			Codex.discover(Codex.KIND_STORY, "jaeger_funk")
			Sfx.play("alarm")
			Music.situation("jaeger")
		"back":
			planet.alarm = ALARM_TIME


## Alle an Bord: weiter mit dem Prolog an Bord. Lebenspunkte kommen mit.
func _to_ship() -> void:
	if _leaving:
		return
	_leaving = true
	var hp := {}
	for m in planet.crew:
		hp[m.display_name] = m.hp
	Game.start_prolog_ship(hp)
	Game.to_ship()


func _draw() -> void:
	_chips.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#07080F"))
	# Kopfzeile: Planet, Crew-Chips, Countdown, Luft in der Kapsel
	HudStyle.text(self, Vector2(4, 12), Loc.t("PROLOG · %s") % Loc.t(planet.display_name), COLOR_TITLE)
	var x := 4.0
	for m in planet.crew:
		var r := Rect2(x, 16 if size.y < 230 else 18, CHIP.x, CHIP.y)
		var sel := m == view.selected
		HudStyle.box(self, r, HudStyle.COLOR_OK if sel else HudStyle.COLOR_EDGE, Color(HudStyle.COLOR_OK, 0.18) if sel else HudStyle.COLOR_BG)
		HudStyle.text(self, r.position + Vector2(4, 9), m.display_name.get_slice(" ", 0), HudStyle.COLOR_TEXT, CHIP.x - 8)
		var ratio := m.hp / m.max_hp
		var color := HudStyle.COLOR_OK if ratio > 0.6 else (HudStyle.COLOR_WARN if ratio > 0.3 else HudStyle.COLOR_BAD)
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2(r.size.x - 6, 2)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position + Vector2(3, r.size.y - 4), Vector2(roundf((r.size.x - 6) * ratio), 2)), color)
		_chips.append({"rect": r, "member": m})
		x += CHIP.x + 4
	var info: Array[String] = []
	if planet.alarm >= 0.0:
		info.append(Loc.t("Späher landet in %d s") % ceili(planet.alarm) if planet.alarm > 0.0 else Loc.t("Späher gelandet!"))
	if planet.air_rect.has_area() and planet.doors.is_empty():
		info.append(Loc.t("Luft in der Kapsel: %d %%") % roundi(planet.air * 100.0))
	var line := " · ".join(info)
	if line != "":
		var color := HudStyle.COLOR_BAD if planet.alarm >= 0.0 and fmod(_time, 1.0) < 0.5 else HudStyle.COLOR_WARN
		HudStyle.text(self, Vector2(x + 6, 27), line, color)
	if _hint_time > 0.0:
		var w := HudStyle.text_width(_hint) + 12
		var r := Rect2(roundf((size.x - w) / 2.0), size.y - 20, w, 15)
		HudStyle.box(self, r, HudStyle.COLOR_SHIELD)
		HudStyle.text(self, r.position + Vector2(6, 11), _hint, HudStyle.COLOR_TEXT)


func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var pos: Vector2 = (make_input_local(event) as InputEventMouseButton).position
	for c in _chips:
		if (c.rect as Rect2).grow(1).has_point(pos):
			Sfx.play("crew_select")
			view.select(null if view.selected == c.member else c.member)
			get_viewport().set_input_as_handled()
			return


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		Game.end_tutorial()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_manual_pause = not _manual_pause
