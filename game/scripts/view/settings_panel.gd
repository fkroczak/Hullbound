class_name SettingsPanel
extends Control
## Einstellungen als Überlagerung, im Hauptmenü und im Spiel (Knopf oben rechts).
## Jede Zeile hat Optionen zum Antippen; die Änderung gilt sofort und wird gespeichert.
## Im Spiel kommen „Weiterspielen“ und „Hauptmenü“ dazu, im Prolog „Prolog beenden“.

signal closed
signal quit_requested

const BOX := Vector2(260, 172)
const ROW_H := 19.0
const COLOR_DIM_BG := Color("#07080F", 0.85)
const COLOR_TITLE := Color("#FDE6BF")

## Im Spiel: zusätzliche Knöpfe für Weiterspielen und Hauptmenü.
var in_game := false
var tutorial := false

var _hits: Array[Dictionary] = []  # {rect, key, value} oder {rect, action}
var _note := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	_note = ""
	visible = true
	queue_redraw()


func _rows() -> Array:
	var rows := [
		{"key": "language", "label": Loc.t("Sprache"), "options": [["de", "Deutsch"], ["en", "English"]],
			"note": Loc.t("Sprache der Texte im Spiel"), "current": Loc.language()},
		{"key": "muted", "label": Loc.t("Ton"), "options": [[false, Loc.t("An")], [true, Loc.t("Aus")]],
			"note": Loc.t("Soundeffekte und Musik an oder aus")},
		{"key": "music_track", "label": Loc.t("Musik"), "options": _track_options(), "note": _track_note()},
		{"key": "crisp_text", "label": Loc.t("Schrift"), "options": [[true, "HD"], [false, "Retro"]],
			"note": Loc.t("HD: Schrift in voller Auflösung · Retro: alles im groben Pixelraster")},
		{"key": "speed", "label": Loc.t("Spieltempo"), "options": [[0.75, Loc.t("Langsam")], [1.0, Loc.t("Normal")], [1.25, Loc.t("Schnell")]],
			"note": Loc.t("Wie schnell Zeit an Bord und im Kampf vergeht")},
		{"key": "auto_pause", "label": Loc.t("Auto-Pause"), "options": [[true, Loc.t("An")], [false, Loc.t("Aus")]],
			"note": Loc.t("Kampf hält an, solange Crew oder Waffe ausgewählt ist")},
		{"key": "shake", "label": Loc.t("Wackeln"), "options": [[true, Loc.t("An")], [false, Loc.t("Aus")]],
			"note": Loc.t("Bildschirm wackelt bei Treffern und Explosionen")},
	]
	if RunShare.available():
		rows.append({"key": "share_logs", "label": Loc.t("Protokolle teilen"), "options": [[RunShare.YES, Loc.t("An")], [RunShare.NO, Loc.t("Aus")]],
			"note": Loc.t("Run-Protokolle anonym für das Balancing senden (ohne Namen, ohne Geräte-ID)")})
	if Settings.has_fullscreen():
		rows.append({"key": "fullscreen", "label": Loc.t("Vollbild"), "options": [[true, Loc.t("An")], [false, Loc.t("Aus")]], "note": Loc.t("Nur am Computer")})
	return rows


## Aus, Auto und die Stücke 1–5 (zum Vergleichen fest einstellbar).
func _track_options() -> Array:
	var opts: Array = [["off", Loc.t("Aus")], ["auto", Loc.t("Auto")]]
	for i in Music.TRACKS.size():
		opts.append([Music.TRACKS[i], str(i + 1)])
	return opts


func _track_note() -> String:
	var track := str(Settings.get_value("music_track"))
	if track in Music.TRACKS:
		return Loc.t("Läuft überall: %s") % Music.title_of(track)
	if track == "off":
		return Loc.t("Keine Hintergrundmusik")
	return Loc.t("Auto: Stück passend zu Ruhe, Ereignis, Händler und Kampf")


func _draw() -> void:
	_hits.clear()
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_DIM_BG)
	var rows := _rows()
	var has_logs := not RunLog.files().is_empty()
	# Zeilen rücken zusammen, wenn der Kasten sonst nicht auf den Bildschirm passt
	var row_h := clampf(floorf((size.y - 4.0 - 30.0 - 22.0 - 26.0) / rows.size()), 15.0, ROW_H)
	var h := 30.0 + rows.size() * row_h + 22.0 + 26.0
	var box := Rect2(((size - Vector2(BOX.x, h)) / 2.0).floor(), Vector2(BOX.x, h))
	HudStyle.box(self, box, HudStyle.COLOR_EDGE_HI)
	HudStyle.text(self, box.position + Vector2(8, 15), Loc.t("EINSTELLUNGEN"), COLOR_TITLE, -1, 11)
	if has_logs:
		# Am Handy liegt das Protokoll im privaten App-Speicher: Zwischenablage ist der Weg nach draußen.
		var label := Loc.t("ALLE PROTOKOLLE KOPIEREN")
		var lw := HudStyle.text_width(label) + 12.0
		_action(Rect2(box.end.x - 8 - lw, box.position.y + 5, lw, 15), label, HudStyle.COLOR_TEXT, "copy_log")
	var y := box.position.y + 26.0
	for row: Dictionary in rows:
		HudStyle.text(self, Vector2(box.position.x + 8, y + 12), row.label, HudStyle.COLOR_TEXT)
		var opts: Array = row.options
		var ow := 52.0 if opts.size() == 3 else 60.0
		if opts.size() > 3:
			ow = floorf((BOX.x - 60.0) / opts.size()) - 3.0
		var x := box.end.x - 8 - opts.size() * (ow + 3) + 3
		var current: Variant = row.get("current", Settings.get_value(row.key))
		for opt: Array in opts:
			var r := Rect2(x, y + 1, ow, row_h - 4)
			var active := _same(current, opt[0])
			HudStyle.button(self, r, opt[1], HudStyle.COLOR_OK if active else HudStyle.COLOR_DIM, active)
			_hits.append({"rect": r, "key": row.key, "value": opt[0]})
			x += ow + 3
		y += row_h
	if _note != "":
		HudStyle.text(self, Vector2(box.position.x + 8, y + 10), _note, HudStyle.COLOR_DIM, box.size.x - 16)
	y += 22.0
	var bw := (box.size.x - 16 - 6) / 2.0
	if in_game:
		_action(Rect2(box.position.x + 8, y, bw, 18), Loc.t("WEITERSPIELEN"), HudStyle.COLOR_OK, "close")
		_action(Rect2(box.position.x + 8 + bw + 6, y, bw, 18), Loc.t("PROLOG BEENDEN") if tutorial else Loc.t("HAUPTMENÜ"), HudStyle.COLOR_WARN, "quit")
	else:
		_action(Rect2(box.position.x + (box.size.x - bw) / 2.0, y, bw, 18), Loc.t("ZURÜCK"), HudStyle.COLOR_TEXT, "close")


func _action(rect: Rect2, label: String, color: Color, action: String) -> void:
	HudStyle.button(self, rect, label, color)
	_hits.append({"rect": rect, "action": action})


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return is_equal_approx(float(a), float(b))
	return a == b


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	accept_event()
	for hit in _hits:
		if not (hit.rect as Rect2).grow(1).has_point(event.position):
			continue
		Sfx.play("ui_click")
		if hit.has("action"):
			if hit.action == "quit":
				quit_requested.emit()
			elif hit.action == "copy_log":
				var count := RunLog.copy_all_to_clipboard()
				if count == 0:
					_note = Loc.t("Kopieren fehlgeschlagen")
				elif count == 1:
					_note = Loc.t("1 Protokoll kopiert – jetzt im Chat einfügen")
				else:
					_note = Loc.t("%d Protokolle kopiert – jetzt im Chat einfügen") % count
			else:
				visible = false
				closed.emit()
		elif hit.key == "share_logs":
			RunShare.set_consent(hit.value == RunShare.YES)
			RunUpload.flush()
			_note = Loc.t("Run-Protokolle anonym für das Balancing senden (ohne Namen, ohne Geräte-ID)")
		else:
			Settings.set_value(hit.key, hit.value)
			# Hinweis neu holen: Nach dem Umstellen der Sprache gleich in der neuen Sprache
			for row: Dictionary in _rows():
				if row.key == hit.key:
					_note = row.note
		queue_redraw()
		return


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		visible = false
		closed.emit()
		get_viewport().set_input_as_handled()
