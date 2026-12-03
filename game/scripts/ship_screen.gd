extends Node2D
## Hauptbildschirm: das eigene Schiff, immer. Hier läuft alles ab:
##
## - **Ruhe** (kein Gegner): Die Zeit an Bord läuft weiter, die Crew löscht, flickt und repariert,
##   die Medbay heilt. Der Sprungantrieb lädt nach jedem Sprung neu (Knopf SPRUNG oben rechts).
## - **Sprung:** SPRUNG (geladen) oder KARTE öffnet die Sternenkarte über dem Schiff. Ein Ziel
##   antippen zeigt das Infofeld, nochmal antippen springt: Warpblase, das Schiff schießt nach
##   rechts davon, Lichtstreifen, im neuen System fliegt es von links herein.
## - **Am Ziel:** Ereignis, Händler oder Reparaturstation als Dialog über dem Schiff (Spiel steht),
##   oder ein Gegner springt herein und der Kampf beginnt.
## - **Kampf:** wie bisher (Energie, Waffen, Crew, Türen, Schleusen). Flucht = SPRUNG, sobald der
##   Antrieb geladen ist, dann Ziel auf der Karte wählen. Nach einem Sieg blendet das Banner von
##   selbst aus (kein Antippen nötig), das Schiff ist wieder in Ruhe.
## - **Boss besiegt** (Jagd): Banner, danach springt das Schiff von selbst in den nächsten Sektor.
## - **Run vorbei** (Niederlage oder letzter Boss): Banner, Antippen führt ins Hauptmenü.

const TOP := 28.0
const BOTTOM_PANEL_Y := 180.0
const INFO_Y := 168.0
const COLOR_PLAYER_BOLT := Color("#FAC775")
const COLOR_ENEMY_BOLT := Color("#E24B4A")
const COLOR_SHIELD := Color("#85B7EB")
## Sichtbarer Rumpf im Sprite (ohne transparenten Rand): links/rechts.
## Rumpf des eigenen Schiffs von links nach rechts im Sprite (Frachter; andere Schiffe: `hull_x` im JSON).
const PLAYER_HULL_X := Vector2(35, 257)
## Sichtbarer Rumpf des Gegners in x (links, rechts); rechts = Breite seiner Grafik.
const ENEMY_HULL_X := Vector2(2, 116)
## Ab dieser Breite zeigt die Crew-Liste Namen.
const WIDE_SCREEN := 440.0
const WARP_OUT := 0.9
const WARP_IN := 1.0
const VICTORY_BANNER := 2.6
const MAP_JUMP_TIME := 0.6

var run: RunState
var state: ShipState
var enemy: ShipState
var battle: Battle

var _shake := 0.0
var _red_flash := 0.0
var _ship_base := Vector2.ZERO
var _enemy_base := Vector2.ZERO
var _time := 0.0
var _explosion_queue: Array[Dictionary] = []  # {delay, pos, strength}
var _can_leave_at := -1.0
var _hint := ""
var _hint_until := 0.0
## "ruhe", "kampf", "warp" (Sprung läuft), "ende" (Run vorbei)
var _phase := "ruhe"
## Selbst pausiert (bleibt, bis man fortsetzt) oder automatisch pausiert (endet mit dem Befehl).
var _manual_pause := false
var _auto_paused := false
## Zeitpunkt (_time) des letzten Hinweises zum Rückzug aus schlechter Luft.
var _retreat_hint_at := -100.0
## Für Sounds: Waffen bereit, Antrieb bereit, letzte Hüllenwarnung.
var _weapons_ready: Array[bool] = []
var _jump_was_ready := false
var _hull_alarm_at := -100.0
## Banner „Sektor geschafft“ nur einmal je Ausgang (nicht nach jedem Dialog dort).
var _cleared_announced := false
## Sound je Waffe (Spieler: so wie es ist, Gegner: tiefer und leiser).
const WEAPON_SOUNDS := {"pulslaser": "laser_pulse", "schwerer_laser": "laser_heavy", "bordkanone": "cannon",
	"salvenlaser": "laser_pulse", "brandkanone": "cannon", "schwere_kanone": "laser_heavy"}
const HULL_ALARM := 0.3

@onready var starfield: Starfield = $Starfield
@onready var world: Node2D = $World
@onready var ship_view: ShipView = $World/ShipView
@onready var enemy_view: ShipView = $World/EnemyView
@onready var effects: Effects = $World/Effects
## Jäger-Drohnen der Hornisse als eigene Figuren (Kind der gegnerischen Schiffsansicht)
var _drones := DroneSwarm.new()
@onready var crew_panel: CrewPanel = $HUD/CrewPanel
@onready var crew_card: CrewCard = $HUD/CrewCard
## Person, deren Karte gezeigt wird (nur bei Auswahl über die Crew-Liste).
var _card_member: CrewMember
@onready var power_panel: PowerPanel = $HUD/PowerPanel
@onready var weapon_panel: WeaponPanel = $HUD/WeaponPanel
@onready var door_panel: DoorPanel = $HUD/DoorPanel
@onready var status_bar: StatusBar = $HUD/StatusBar
@onready var resource_bar: ResourceBar = $HUD/ResourceBar
@onready var info: Label = $HUD/Info
@onready var damage_flash: ColorRect = $HUD/DamageFlash
@onready var warp_flash: ColorRect = $HUD/WarpFlash
@onready var banner: Label = $HUD/Banner
## Am Run-Ende unter dem Banner: legt das Run-Protokoll in die Zwischenablage.
var log_button: HudButton
## Am Run-Ende einmalig: Protokolle anonym teilen? (RunShare)
var share_buttons: Array[HudButton] = []
var _log_file := ""
@onready var legend: Legend = $HUD/Legend
@onready var help_button: HelpButton = $HUD/HelpButton
@onready var jump_button: JumpButton = $HUD/JumpButton
@onready var map_button: HudButton = $HUD/MapButton
@onready var pause_button: PauseButton = $HUD/PauseButton
@onready var pause_overlay: ColorRect = $HUD/PauseOverlay
@onready var pause_label: Label = $HUD/PauseLabel
@onready var dialog: EventDialog = $HUD/EventDialog
@onready var map_view: MapView = $HUD/MapView
## Im Code angelegt: Menüknopf (oben rechts), Einstellungen und Tutorial-Hinweise.
var menu_button: HudButton
## Schiffsausbau: Knopf SCHIFF oben und die Überlagerung mit Systemen, Waffen und Perks.
var ship_button: HudButton
var ship_panel: ShipPanel
var shop_panel: ShopPanel
var settings_panel: SettingsPanel
var coach: TutorialCoach
## Teleporter (Entern Schritt 3): Knopf über der Türleiste, nur im Kampf mit Teleporter an Bord.
var tele_button: HudButton
## TELEPORTER gedrückt: Leute im Teleporterraum an- und abwählen, der nächste Tipp aufs Gegnerschiff
## wählt den Zielraum.
var _beam_mode := false
## Wer beim Hinüberbeamen mitkommt (Auswahl im Teleporterraum).
var _beam_pick: Array[CrewMember] = []
## Laufender Außeneinsatz auf einer Planetenkarte (sonst null).
var _away: AwayMission
## Tutorial: Energie wurde verteilt, Tür oder Schleuse geschaltet, Kampf gewonnen.
var _tut_power := false
var _tut_won := false
## Zwischensequenzen (data/cutscenes.json) über allem, eigene Ebene.
var cutscene: CutscenePlayer


func _ready() -> void:
	enemy_view.add_child(_drones)
	run = Game.ensure_run()
	state = run.ship
	var texture: Texture2D = load(state.layout.sprite_path)
	ship_view.setup(state)
	enemy_view.visible = false
	crew_panel.setup(state)
	power_panel.setup(state, texture)
	weapon_panel.setup(state, null)
	door_panel.setup(state)
	status_bar.setup(state)
	resource_bar.setup(run)
	legend.setup(state.layout, texture)
	jump_button.setup(state, run)
	map_view.setup(run)
	map_view.visible = false
	ship_view.selection_changed.connect(_on_selection_changed)
	enemy_view.room_tapped.connect(_on_enemy_room)
	enemy_view.away_selected.connect(_on_away_selected)
	ship_view.crew_picked.connect(_on_beam_pick)
	weapon_panel.selection_changed.connect(func(idx: int) -> void: enemy_view.aim_selected = idx)
	weapon_panel.selection_changed.connect(_on_order_selection)
	ship_view.hatch_toggled.connect(_on_hatch_toggled)
	power_panel.system_tapped.connect(_on_system_tapped)
	door_panel.changed.connect(_show_hint)
	help_button.pressed.connect(func() -> void: legend.visible = true)
	Sfx.loop("ship_hum", 1.0)
	jump_button.jump_requested.connect(_on_jump_requested)
	map_button.pressed.connect(func() -> void: _open_map())
	pause_button.toggled_pause.connect(_toggle_pause)
	pause_button.toggled_auto.connect(_toggle_auto_pause)
	crew_panel.crew_selected.connect(_on_crew_selected)
	banner.gui_input.connect(_on_banner_input)
	dialog.chosen.connect(_on_choice)
	map_view.node_tapped.connect(_on_map_node)
	map_view.background_tapped.connect(func() -> void:
		map_view.selected = -1
		map_view.hint = _map_hint())
	map_view.distress_pressed.connect(_on_distress)
	map_view.closed.connect(func() -> void:
		Sfx.play("map_close")
		_close_map())
	_setup_menu()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_on_selection_changed(null, -1)
	_discover()
	starfield.reseed(hash([run.seed_value, run.sector, run.current]))
	_setup_cutscenes()
	if run.is_hunt() and not Game.tutorial and run.sector == 1 and run.total_jumps == 0:
		_play_cutscenes(["aufbruch"])  # neue Jagd: Aufbruch von Keth-4 (nur beim ersten Mal von selbst)
	# Ankunft: Schiff fliegt herein, dann gilt, was am Knoten wartet
	_phase = "warp"
	_warp_in(_enter_node)


# --- Zwischensequenzen ---


func _setup_cutscenes() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60  # über Außeneinsatz (50) und HUD
	add_child(layer)
	cutscene = CutscenePlayer.new()
	cutscene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cutscene)
	var outside := state.layout.sprite_path.get_basename() + "_aussen.png"
	cutscene.player_ship = outside if ResourceLoader.exists(outside) else state.layout.sprite_path
	cutscene.finished.connect(func() -> void: _layout())


## Zwischensequenzen der Geschichte abspielen (nur in der Jagd, nicht im Prolog; jede nur beim
## ersten Mal von selbst). Das Spiel steht, solange eine läuft.
func _play_cutscenes(ids: Array) -> void:
	if cutscene == null or Game.tutorial or not run.is_hunt():
		return
	for m in state.crew:
		if m.is_captain():
			cutscene.captain = m.display_name.get_slice(" ", 0)
	ship_view.select(null)
	weapon_panel.select(-1)
	cutscene.play(ids)


# --- Menü, Einstellungen, Tutorial, Lexikon ---


func _setup_menu() -> void:
	var hud := $HUD
	menu_button = HudButton.new()
	menu_button.bars = true
	hud.add_child(menu_button)
	menu_button.pressed.connect(_open_settings)
	ship_button = HudButton.new()
	ship_button.label = "SCHIFF"
	hud.add_child(ship_button)
	hud.move_child(ship_button, map_button.get_index() + 1)  # unter Dialogen und Karte
	ship_button.pressed.connect(_open_ship_panel)
	coach = TutorialCoach.new()
	coach.visible = Game.tutorial
	coach.check = _tutorial_done
	coach.focus = _tutorial_focus
	coach.allowed = _tutorial_allowed
	coach.always = func() -> Array: return [Rect2(menu_button.position, menu_button.size)]
	coach.bypass = func() -> bool: return settings_panel.visible
	coach.step_started.connect(_on_coach_step)
	hud.add_child(coach)
	if Game.tutorial:
		coach.start()
	ship_panel = ShipPanel.new()
	hud.add_child(ship_panel)
	ship_panel.changed.connect(_on_refit)
	ship_panel.closed.connect(func() -> void: Game.save())
	shop_panel = ShopPanel.new()
	hud.add_child(shop_panel)
	shop_panel.changed.connect(func() -> void:
		_on_refit()
		crew_panel.setup(state)
		_discover()
		Game.save())
	shop_panel.closed.connect(func() -> void:
		Game.save()
		_layout())
	settings_panel = SettingsPanel.new()
	settings_panel.in_game = true
	settings_panel.tutorial = Game.tutorial
	hud.add_child(settings_panel)
	settings_panel.closed.connect(_on_settings_closed)
	settings_panel.quit_requested.connect(_quit_to_title)
	pause_button.auto_pause = Settings.get_value("auto_pause")
	power_panel.system_tapped.connect(func(_system: String, changed: bool) -> void:
		_tut_power = _tut_power or changed)
	tele_button = HudButton.new()
	tele_button.label = "TELEPORTER"
	tele_button.visible = false
	hud.add_child(tele_button)
	hud.move_child(tele_button, map_button.get_index() + 1)  # unter Dialogen und Karte
	tele_button.pressed.connect(_on_teleporter_pressed)


func _open_settings() -> void:
	ship_view.select(null)
	weapon_panel.select(-1)
	settings_panel.open()


## Schiffsausbau öffnen: nur außerhalb des Kampfs, ohne Sprung und ohne offenen Dialog.
func _open_ship_panel() -> void:
	if _phase != "ruhe" or not run.can_refit():
		ship_button.deny()
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Ausbauen geht nur außerhalb des Kampfs"))
		return
	Sfx.play("ui_click")
	ship_view.select(null)
	weapon_panel.select(-1)
	ship_panel.open(run)


## Nach einem Kauf oder Umbau: Waffenleiste neu aufbauen, Lexikon und Spielstand aktualisieren.
func _on_refit() -> void:
	weapon_panel.setup(state, null)
	_layout()
	_discover()
	Game.save()


func _on_settings_closed() -> void:
	pause_button.auto_pause = Settings.get_value("auto_pause")
	if not pause_button.auto_pause and _auto_paused:
		_auto_paused = false
		_apply_pause()


## Zurück ins Hauptmenü. Gespeichert wird nur außerhalb von Kampf und Sprung; sonst gilt der Stand davor.
func _quit_to_title() -> void:
	if Game.tutorial:
		Game.end_tutorial()
		return
	if Game.can_save:
		Game.save()
	Game.run = null
	Game.to_title()


## Lexikon: eigene Crew-Spezies und das gegnerische Schiff als entdeckt vermerken.
func _discover() -> void:
	var fresh: Array[String] = []
	if Codex.discover(Codex.KIND_SHIP, state.layout.id):
		fresh.append(Loc.t(state.layout.display_name))
	for member in state.crew:
		if Codex.discover(Codex.KIND_SPECIES, member.species):
			fresh.append(Species.display_name(member.species))
	if enemy and Codex.discover(Codex.KIND_SHIP, enemy.layout.id):
		fresh.append(Loc.t(enemy.layout.display_name))
	# Story: Fragmente zum erreichten Sektor der Jagd (data/story.json, "sector")
	if run.is_hunt() and not Game.tutorial:
		for id in Codex.story_for_sector(run.sector):
			if Codex.discover(Codex.KIND_STORY, id):
				fresh.append(Loc.t(str(Codex.story(id).get("title", id))))
	if not fresh.is_empty():
		_show_hint(Loc.t("Neu im Lexikon: ") + ", ".join(fresh), 3.0)


func _tutorial_done(id: String) -> bool:
	match id:
		"select":
			return ship_view.selected != null
		"move":
			return ship_view.last_order != null
		"power":
			return _tut_power
		"pause":
			return is_paused()
		"unpause":
			return not is_paused()
		"jump":
			return map_view.visible or _phase != "ruhe"
		"map":
			return run.total_jumps > 0 and _phase == "ruhe"
		"target":
			if battle == null:
				_on_coach_step("scout")  # Späher kam noch nicht (Schiff war beim Schrittwechsel im Anflug)
			return battle != null and battle.player_has_target()
		"win":
			return _tut_won or (battle == null and _phase == "ruhe" and run.total_jumps > 0)
	return false


func _tutorial_focus(id: String) -> Rect2:
	match id:
		"select":
			return Rect2(crew_panel.position, crew_panel.size)
		"power":
			return Rect2(power_panel.position, power_panel.size)
		"doors":
			return Rect2(door_panel.position, door_panel.size)
		"pause", "unpause":
			return Rect2(pause_button.position, pause_button.size)
		"jump":
			var broken := _broken_jump_system()
			if broken != "":
				var room := state.layout.room_of_system(broken)
				return ship_view.get_global_transform() * state.layout.room_rect(room)
			return Rect2(jump_button.position, jump_button.size)
		"scout":
			return Rect2(weapon_panel.position, weapon_panel.size)
		"target":
			if enemy_view.visible:
				return Rect2(enemy_view.position, enemy_view.get_size())
		"aboard":
			return Rect2(status_bar.position, Vector2(resource_bar.position.x + resource_bar.size.x - status_bar.position.x, 24))
	return Rect2()


## Prolog an Bord: Was in einem Schritt antippbar ist (der Rest ist gesperrt und abgedunkelt).
## null = nur der Rahmen aus _tutorial_focus.
func _tutorial_allowed(id: String) -> Variant:
	match id:
		"target":
			return [_rect_of(enemy_view)]
		"win":
			# Durchhalten: Kampf führen (Crew, Türen, Energie, Waffen, Ziele, Pause), aber nicht springen
			return [_rect_of(ship_view), _rect_of(enemy_view), Rect2(crew_panel.position, crew_panel.size),
				Rect2(power_panel.position, power_panel.size), Rect2(weapon_panel.position, weapon_panel.size),
				Rect2(door_panel.position, door_panel.size), Rect2(pause_button.position, pause_button.size)]
		"jump":
			var out := [Rect2(jump_button.position, jump_button.size)]
			if _broken_jump_system() != "" or state.operator_of_system("cockpit") == null:
				# Erst reparieren bzw. das Cockpit besetzen: Crew wählen und Raum antippen
				out.append_array([_rect_of(ship_view), Rect2(crew_panel.position, crew_panel.size)])
			return out
		"map":
			# Ziel antippen; SPRUNG und KARTE bleiben frei, falls die Karte mit ZURÜCK geschlossen wurde
			return [Rect2(map_view.position, map_view.size), Rect2(jump_button.position, jump_button.size),
				Rect2(map_button.position, map_button.size)]
	return null


func _rect_of(view: ShipView) -> Rect2:
	return view.get_global_transform() * Rect2(Vector2.ZERO, view.get_size())


## Prolog an Bord: Beim Schritt „scout“ stößt der Jäger-Späher herab (Kampf am Startknoten).
func _on_coach_step(id: String) -> void:
	if id == "scout" and battle == null and _phase == "ruhe":
		run.pending_battle[run.current] = {}
		_start_battle()
	elif id == "jump" and _broken_jump_system() != "":
		_show_hint(_broken_jump_hint(), 8.0)


## Zerstörtes System, ohne das der Sprungantrieb nicht lädt ("antrieb" oder "cockpit"), sonst "".
## Repariert wird nur, wenn jemand im Raum steht; der Prolog zeigt dann auf den Raum.
func _broken_jump_system() -> String:
	for id in ["antrieb", "cockpit"]:
		var sys: ShipSystem = state.systems.get(id)
		if sys and sys.usable() <= 0:
			return id
	return ""


func _broken_jump_hint() -> String:
	if _broken_jump_system() == "cockpit":
		return Loc.t("Cockpit zerstört: jemanden zum Reparieren ins Cockpit schicken")
	return Loc.t("Antrieb zerstört: jemanden zum Reparieren in den Antriebsraum schicken")


# --- Ablauf ---


## Am Knoten: offener Dialog, wartender Gegner oder Ruhe. Nach dem Boss weiter in den nächsten Sektor.
func _enter_node() -> void:
	Game.can_save = true
	if run.result != "":
		_show_run_over()
		return
	if not run.away.is_empty():
		_phase = "ruhe"
		_open_away()
		return
	if not run.dialog.is_empty():
		_phase = "ruhe"
		_show_run_dialog()
		Sfx.play("dialog_open")
		return
	if run.needs_battle():
		_start_battle()
		return
	if run.sector_cleared:
		# Sektor geschafft (Boss besiegt bzw. Ausgang erreicht): Man bleibt hier, bis man selbst
		# mit SPRUNG in den nächsten Sektor springt. Erst dann kommt die neue Karte.
		_phase = "ruhe"
		if _cleared_announced:
			return
		_cleared_announced = true
		var text := _sector_cleared_text()
		if run.last_reward != "":
			text += "\n" + Loc.t("Beute: ") + run.last_reward
		_show_banner_text(text + "\n" + Loc.t("SPRUNG führt in den nächsten Sektor"), VICTORY_BANNER)
		Sfx.play("sector_clear")
		return
	_phase = "ruhe"
	if run.jumps_done() == 0:
		_show_hint(Loc.t("Sektor %d · Antrieb lädt · dann SPRUNG antippen und Ziel wählen") % run.sector, 4.0)


func _start_battle() -> void:
	_phase = "kampf"
	Game.can_save = false
	enemy = run.create_enemy()
	battle = Battle.new(state, enemy)
	state.hull_damage_factor = run.hull_damage_factor()
	state.sabotage_time_factor = run.sabotage_time_factor()
	battle.flee_chance = run.enemy_flee_chance()
	battle.flee_hull = run.enemy_flee_hull()
	battle.enemy_may_flee = battle.flee_chance > 0.0
	battle.enemy_hold = Game.tutorial  # Prolog: der Späher schießt erst, wenn du ein Ziel gewählt hast
	var boss_intro := _setup_boss_battle()
	effects.battle = battle
	enemy_view.setup(enemy)
	enemy_view.aim_weapons = state.weapons
	enemy_view.aim_selected = -1
	enemy_view.own_away = state.away
	weapon_panel.setup(state, enemy)
	enemy_view.visible = true
	_end_beam_mode()
	_layout()
	_discover()
	var who := Loc.t(enemy.layout.display_name)
	_weapons_ready.clear()
	Sfx.play("warp_in", -3.0, 0.85)
	if run.hunter_battle:
		Sfx.play("alarm")
		if not is_equal_approx(state.hull_damage_factor, 1.0):
			_show_hint(Loc.t("Die Jäger haben euch eingeholt: %s! Hüllenschaden ×%s") % [who, HudStyle.factor(state.hull_damage_factor)], 4.0)
		else:
			_show_hint(Loc.t("Die Jäger haben euch eingeholt: %s!") % who, 3.0)
	elif boss_intro != "":
		Sfx.play("alarm")
		_show_hint(boss_intro, 6.0)
	elif run.is_elite(run.current) and not run.pending_battle.has(run.current):
		Sfx.play("alarm")
		_show_hint(Loc.t("Elite-Gegner: %s · stärker, mehr Beute") % who, 4.0)
	else:
		_show_hint(Loc.t("Feindkontakt: %s") % who, 3.0)
	# Gegner springt herein: Blase fällt zusammen, Schiff gleitet von rechts an seinen Platz
	enemy_view.position = _enemy_base + Vector2(220, 0)
	effects.warp_bubble(enemy_view, enemy_view.shield_ellipse()[0], enemy_view.shield_ellipse()[1], WARP_IN, false)
	var tween := create_tween()
	tween.tween_property(enemy_view, "position", _enemy_base, WARP_IN).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## Sieg, Niederlage oder Flucht: Kampf auflösen, Gegner weg.
func _end_battle() -> void:
	battle = null
	_drones.setup(null, enemy_view)
	effects.battle = null
	enemy = null
	enemy_view.visible = false
	weapon_panel.setup(state, null)
	weapon_panel.select(-1)
	Game.can_save = true


# --- Sprung ---


func _on_jump_requested() -> void:
	if _phase in ["warp", "ende"]:
		return
	if _battle_decided():
		jump_button.deny()  # Gegner zerstört oder weg: erst das Kampfende abwarten
		Sfx.play("ui_deny")
		return
	var why := jump_button.reason()
	if why == "" and run.can_leave_sector(_in_flight()):
		_sector_jump()
		return
	if why != "" and why != "kein Treibstoff":
		jump_button.deny()
		Sfx.play("ui_deny")
		match why:
			"Pilot?":
				_show_hint(_pilot_hint())
			"Antrieb?":
				_show_hint(_broken_jump_hint() if _broken_jump_system() == "antrieb" else Loc.t("Sprung: Der Antrieb braucht Energie"), 4.0)
			_:
				_show_hint(Loc.t("Sprungantrieb lädt noch (%s)") % why)
		return
	_open_map()


func _open_map() -> void:
	if _phase in ["warp", "ende"]:
		return
	Sfx.play("map_open")
	map_view.refresh()
	map_view.can_jump = state.jump_ready() and not _battle_decided()
	map_view.in_flight = _in_flight()
	map_view.hint = _map_hint()
	map_view.visible = true
	ship_view.select(null)
	weapon_panel.select(-1)


## Laufender, noch nicht entschiedener Kampf: Ein Sprung jetzt ist eine Flucht.
func _in_flight() -> bool:
	return battle != null and _phase == "kampf" and battle.outcome == ""


## Kampf entschieden (Gegner zerstört, entkommen oder eigene Niederlage), die Auflösung läuft noch.
## Ein Sprung in dieser Zeit hätte den Sieg als Flucht verbucht und das Ergebnis danach doppelt.
func _battle_decided() -> bool:
	return battle != null and battle.outcome != ""


## Warum das Cockpit nicht reicht: niemand an der Konsole oder Cockpit zerstört.
func _pilot_hint() -> String:
	if state.operator_of_system("cockpit") != null and state.level("cockpit") <= 0:
		return Loc.t("Sprung: Das Cockpit ist zerstört, erst reparieren")
	return Loc.t("Sprung: Jemand muss ins Cockpit")


func _close_map() -> void:
	map_view.visible = false
	map_view.selected = -1


func _map_hint() -> String:
	if run.can_send_distress():
		if run.is_hunt():
			return Loc.t("Kein Treibstoff mehr: Notsignal senden (Front +1) und hoffen, dass Freunde antworten")
		return Loc.t("Kein Treibstoff mehr: Notsignal senden und hoffen, dass Freunde antworten")
	if run.sector_cleared:
		return Loc.t("Sektor geschafft: SPRUNG führt in den nächsten Sektor · ZURÜCK zum Schiff")
	if not state.jump_ready():
		match jump_button.reason():
			"Pilot?":
				if state.operator_of_system("cockpit") != null:
					return Loc.t("Cockpit zerstört: Karte nur ansehen · ZURÜCK zum Schiff")
				return Loc.t("Cockpit nicht besetzt: Karte nur ansehen · ZURÜCK zum Schiff")
			"Antrieb?":
				if _broken_jump_system() == "antrieb":
					return Loc.t("Antrieb zerstört: erst reparieren · ZURÜCK zum Schiff")
				return Loc.t("Antrieb ohne Energie: Karte nur ansehen · ZURÜCK zum Schiff")
		return Loc.t("Antrieb lädt noch: Karte nur ansehen · ZURÜCK zum Schiff")
	if _phase == "kampf" and run.fuel < run.jump_cost():
		return Loc.t("Kein Treibstoff: Flucht unmöglich · ZURÜCK zum Schiff")
	if _phase == "kampf":
		return Loc.t("Flucht: Ziel antippen, nochmal antippen springt")
	if run.is_hunt() and run.jumps_done() == 0:
		return Loc.t("Gelbes Ziel antippen, nochmal antippen springt · Boss am Ausgang rechts · Jäger von links")
	return Loc.t("Gelbes Ziel antippen, nochmal antippen springt")


func _on_map_node(id: int) -> void:
	var can := map_view.reachable(id)
	if not can:
		Sfx.play("ui_deny" if id != run.current else "ui_click")
		map_view.selected = id if run.node().links.has(id) else -1
		if run.sector_cleared:
			map_view.hint = _map_hint()
		elif id == run.current:
			map_view.hint = Loc.t("Hier ist das Schiff gerade")
		elif not run.node().links.has(id):
			map_view.hint = Loc.t("Zu weit weg: nur direkt verbundene Ziele")
		elif not state.jump_ready():
			match jump_button.reason():
				"Pilot?":
					map_view.hint = _pilot_hint()
				"Antrieb?":
					map_view.hint = Loc.t("Sprung: Der Antrieb braucht Energie")
				_:
					map_view.hint = Loc.t("Antrieb lädt noch (%d %%)") % floori(state.jump_charge * 100.0)
		elif run.fuel < run.jump_cost():
			map_view.hint = Loc.t("Kein Treibstoff: Flucht unmöglich") if map_view.in_flight \
				else Loc.t("Kein Treibstoff für den Sprung: Notsignal senden")
		return
	if map_view.selected != id:
		map_view.selected = id
		map_view.hint = Loc.t("Nochmal antippen: springen") + (Loc.t(" · Achtung, Jäger!") if run.is_overrun(id) else "")
		Sfx.play("map_select")
		return
	_jump(id)


## Sprung zum Ziel: im Kampf zuerst die Flucht, dann Abflug mit Warpblase, Ankunft im neuen System.
func _jump(id: int) -> void:
	_phase = "warp"
	Game.can_save = false
	_manual_pause = false
	_auto_paused = false
	_apply_pause()
	var from := run.current
	if battle:
		battle.player_jump()
		battle.take_events()
		run.finish_battle("entkommen")
	run.jump_to(id)
	Game.save()
	map_view.ship_from = from
	map_view.ship_to = id
	map_view.hint = Loc.t("Sprung …")
	Sfx.play("map_travel")
	var tween := create_tween()
	tween.tween_method(map_view.set_ship_t, 0.0, 1.0, MAP_JUMP_TIME)
	tween.tween_callback(func() -> void:
		_close_map()
		_warp_out(_arrive))


func _arrive() -> void:
	_end_battle()
	map_view.refresh()
	if run.quest_note != "":
		_show_hint(run.quest_note, 4.0)
		run.quest_note = ""
	starfield.reseed(hash([run.seed_value, run.sector, run.current, run.total_jumps]))
	_warp_in(_enter_node)


func _sector_jump() -> void:
	var flight := _in_flight()
	if not run.can_leave_sector(flight):
		return
	_phase = "warp"
	Game.can_save = false
	_cleared_announced = false
	_manual_pause = false
	_auto_paused = false
	_apply_pause()
	if flight:
		# Kampf am geschafften Ausgang (z. B. nach einem Notsignal): Flucht in den nächsten Sektor.
		battle.player_jump()
		battle.take_events()
		run.finish_battle("entkommen")
	_warp_out(func() -> void:
		run.leave_sector()
		Game.save()
		var note := run.quest_note
		_arrive()
		_play_cutscenes(["sektor_%d" % run.sector])
		var text: String = Loc.t("Sektor %d · neue Karte, die Jäger beginnen von vorn") % run.sector if run.is_hunt() else Loc.t("Sektor %d") % run.sector
		_show_hint(text + (" · " + note if note != "" else ""), 4.0))


## Abflug: Blase baut sich auf, Schiff leuchtet, schießt nach rechts davon, Sterne werden zu Streifen.
func _warp_out(done: Callable) -> void:
	Sfx.lead("warp_out", WARP_OUT + 0.6)
	ship_view.select(null)
	var e := ship_view.shield_ellipse()
	effects.warp_bubble(ship_view, e[0], e[1], WARP_OUT * 0.6, true)
	var tween := create_tween()
	tween.tween_property(ship_view, "modulate", Color(1.6, 1.7, 2.0, 1.0), WARP_OUT * 0.5)
	tween.parallel().tween_property(starfield, "warp", 1.0, WARP_OUT)
	tween.tween_callback(func() -> void:
		effects.warp_streaks(Rect2(ship_view.position + Vector2(_player_hull_x().x, 10), Vector2(_player_hull_x().y - _player_hull_x().x, ship_view.get_size().y - 20)), Vector2.RIGHT, Color("#D3E6F8")))
	tween.tween_property(ship_view, "position", _ship_base + Vector2(get_viewport_rect().size.x, 0), WARP_OUT * 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_property(warp_flash, "color", Color(0.85, 0.9, 1.0, 0.9), 0.08)
	tween.tween_callback(done)


## Ankunft: Sterne bremsen ab, Schiff gleitet von links herein, die Blase fällt in sich zusammen.
func _warp_in(done: Callable) -> void:
	ship_view.position = _ship_base - Vector2(get_viewport_rect().size.x * 0.8, 0)
	ship_view.modulate = Color(1.6, 1.7, 2.0, 1.0)
	starfield.warp = 1.0
	Sfx.lead("warp_in", WARP_IN + 0.8)
	var e := ship_view.shield_ellipse()
	var tween := create_tween()
	tween.tween_property(warp_flash, "color", Color(0.85, 0.9, 1.0, 0.0), 0.3)
	tween.parallel().tween_property(starfield, "warp", 0.0, WARP_IN).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ship_view, "position", _ship_base, WARP_IN).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ship_view, "modulate", Color.WHITE, WARP_IN)
	tween.parallel().tween_callback(func() -> void: effects.warp_bubble(ship_view, e[0], e[1], WARP_IN * 0.9, false))
	tween.tween_callback(done)


## Situation für die Hintergrundmusik (siehe Music).
func _music_situation() -> String:
	if _phase == "ende":
		return "ende"
	if cutscene and cutscene.visible:
		return "ereignis"
	if _phase == "kampf":
		return "jaeger" if run.hunter_battle else "piraten"
	if shop_panel.visible or (dialog.visible and str(run.dialog.get("scene", "")) == "station"):
		return "station"
	if dialog.visible:
		return "ereignis"
	return "ruhe"


# --- Dialoge ---


## Offener Dialog des Runs: der Händler als eigener Bildschirm, alles andere im Ereignis-Dialog.
func _show_run_dialog() -> void:
	if run.is_shop_open():
		dialog.show_dialog({})
		shop_panel.open(run)
	else:
		dialog.show_dialog(run.dialog)


func _on_choice(index: int) -> void:
	Sfx.play("dialog_choice")
	call_deferred("_discover")
	run.choose(index)
	Game.save()
	if not run.away.is_empty():
		dialog.show_dialog({})
		_open_away()
		return
	if not run.dialog.is_empty():
		_show_run_dialog()
		return
	dialog.show_dialog({})
	if run.result != "":
		_show_run_over()
	elif run.needs_battle():
		_start_battle()


## Außeneinsatz (Planeten-Ereigniskette): die begehbare Karte über allem, das Schiff steht so lange.
func _open_away() -> void:
	if _away:
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_away = AwayMission.new()
	layer.add_child(_away)
	_away.setup(run)
	_away.finished.connect(_on_away_finished)
	Sfx.play("dialog_open")


func _on_away_finished(success: bool, hp: Dictionary, found: int) -> void:
	run.finish_away(success, hp, found)
	_away.get_parent().queue_free()
	_away = null
	call_deferred("_discover")
	Game.save()
	if run.result != "":
		_show_run_over()
	elif not run.dialog.is_empty():
		_show_run_dialog()
		Sfx.play("dialog_open")
	elif run.needs_battle():
		_start_battle()


func _on_distress() -> void:
	if run.send_distress():
		Sfx.play("distress")
		Game.save()
		_close_map()
		if run.dialog.is_empty():
			_show_hint(Loc.t("Die Jäger haben das Notsignal gehört!"), 3.0)
			_enter_node()  # hinter der Front: die Jäger antworten
		else:
			_show_run_dialog()


# --- Pause ---


func is_paused() -> bool:
	return _manual_pause or _auto_paused


func _toggle_pause() -> void:
	if is_paused():
		_manual_pause = false
		_auto_paused = false
		Sfx.play("resume")
	else:
		_manual_pause = true
		Sfx.play("pause")
	_apply_pause()


func _toggle_auto_pause() -> void:
	pause_button.auto_pause = not pause_button.auto_pause
	Settings.set_value("auto_pause", pause_button.auto_pause)
	Sfx.play("ui_click")
	if not pause_button.auto_pause and _auto_paused:
		_auto_paused = false
		_apply_pause()
	_show_hint(Loc.t("Auto-Pause ") + (Loc.t("an: Kampf hält beim Auswählen von Crew oder Waffe an") if pause_button.auto_pause else Loc.t("aus")))


## Auto-Pause (nur im Kampf): Auswahl einer Figur oder Waffe hält an, Befehl oder Abwählen läuft weiter.
func _on_order_selection(idx: int) -> void:
	if not pause_button.auto_pause or _phase != "kampf" or battle == null or battle.outcome != "":
		if _auto_paused:
			_auto_paused = false
			_apply_pause()
		return
	var selecting := idx >= 0 or ship_view.selected != null or weapon_panel.selected >= 0 or enemy_view.selected != null
	if selecting and not _manual_pause and not _auto_paused:
		_auto_paused = true
		_apply_pause()
	elif not selecting and _auto_paused:
		_auto_paused = false
		_apply_pause()


func _apply_pause() -> void:
	var paused := is_paused()
	pause_button.paused = paused
	pause_overlay.visible = paused
	pause_label.visible = paused
	pause_label.text = Loc.t("PAUSE") if _manual_pause else Loc.t("AUTO-PAUSE")
	if paused and not _manual_pause and not _beam_mode and ship_view.selected == null and weapon_panel.selected < 0 \
			and enemy_view.selected == null:
		# Auto-Pause ohne Auswahl (Enterkommando-Warnung): Antippen einer freien Stelle läuft weiter
		pause_label.text = Loc.t("AUTO-PAUSE · Tippen: weiter")
	effects.set_process(not paused)
	starfield.set_process(not paused)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and not settings_panel.visible:
		_open_settings()
		get_viewport().set_input_as_handled()


# --- Layout ---


## Oben links Hülle und Schilde, Mitte Ressourcen, rechts Sprung, Karte, Pause, Hilfe.
## Links die Crew-Liste, daneben das eigene Schiff, rechts der Gegner. Unten Energie, Waffen, Türen.
func _player_hull_x() -> Vector2:
	var hx: Array = state.layout.stats.get("hull_x", []) if state else []
	return Vector2(hx[0], hx[1]) if hx.size() == 2 else PLAYER_HULL_X


func _layout() -> void:
	var view_size := get_viewport_rect().size
	crew_panel.compact = view_size.x < WIDE_SCREEN
	_show_card()
	status_bar.position = Vector2(2, 2)
	help_button.size = Vector2(18, 24)
	pause_button.size = Vector2(20, 24)
	map_button.size = Vector2(34, 24)
	jump_button.size = Vector2(56, 24)
	menu_button.size = Vector2(18, 24)
	ship_button.size = Vector2(HudStyle.text_width(Loc.t(ship_button.label)) + 10.0, 24)
	ship_button.enabled = _phase == "ruhe" and run.can_refit()
	menu_button.position = Vector2(view_size.x - menu_button.size.x - 2, 2)
	help_button.position = menu_button.position - Vector2(help_button.size.x + 2, 0)
	pause_button.position = help_button.position - Vector2(pause_button.size.x + 2, 0)
	map_button.position = pause_button.position - Vector2(map_button.size.x + 2, 0)
	jump_button.position = map_button.position - Vector2(jump_button.size.x + 2, 0)
	ship_button.position = jump_button.position - Vector2(ship_button.size.x + 2, 0)
	var res_left := status_bar.position.x + status_bar.size.x + 3
	resource_bar.size.x = minf(resource_bar.content_width(), maxf(ship_button.position.x - res_left - 3, 56.0))
	resource_bar.position = Vector2(res_left, 2)
	crew_panel.position = Vector2(2, TOP + 2.0)
	crew_panel.max_height = BOTTOM_PANEL_Y - 3.0 - crew_panel.position.y
	var left := crew_panel.position.x + crew_panel.slot().x + 2.0
	var ship_size := ship_view.get_size()
	var play_h := BOTTOM_PANEL_Y - TOP - 12.0
	_ship_base = Vector2(left - _player_hull_x().x, TOP + (play_h - ship_size.y) / 2.0 + 2.0).floor()
	if _phase != "warp":
		ship_view.position = _ship_base
	var player_right := _ship_base.x + _player_hull_x().y
	var enemy_size := enemy_view.get_size()
	var hull_right := enemy_size.x if enemy_size.x > 0.0 else ENEMY_HULL_X.y
	var enemy_w := hull_right - ENEMY_HULL_X.x
	var free := view_size.x - player_right
	var enemy_x := player_right + (free - enemy_w) / 2.0 - ENEMY_HULL_X.x
	enemy_x = minf(enemy_x, view_size.x - hull_right - 2.0)
	# Mittig zum eigenen Schiff, aber Name und Hüllenbalken über dem Sprite (26 px) bleiben unter der
	# Kopfzeile, und große Schiffe (Bosse) ragen nicht in die Infozeile.
	var enemy_y := _ship_base.y + (ship_size.y - enemy_size.y) / 2.0
	enemy_y = minf(maxf(enemy_y, TOP + 26.0), INFO_Y - enemy_size.y)
	_enemy_base = Vector2(enemy_x, enemy_y).floor()
	enemy_view.position = _enemy_base
	power_panel.position = Vector2(2, BOTTOM_PANEL_Y)
	door_panel.position = Vector2(view_size.x - door_panel.size.x - 2, BOTTOM_PANEL_Y)
	var weapons_x := power_panel.position.x + power_panel.size.x + 3.0
	weapon_panel.fit_width(door_panel.position.x - 3.0 - weapons_x)
	weapon_panel.position = Vector2(weapons_x, BOTTOM_PANEL_Y)
	tele_button.size = Vector2(maxf(HudStyle.text_width(Loc.t("ZURÜCKBEAMEN")) + 10.0, 60.0), 24)
	tele_button.position = Vector2(view_size.x - tele_button.size.x - 2, BOTTOM_PANEL_Y - tele_button.size.y - 14)
	info.position = Vector2(left, INFO_Y)
	info.size.x = view_size.x - left - 4
	_place_crew_card()
	coach.left_x = crew_panel.position.x + crew_panel.slot().x + 4.0
	coach.top_y = TOP + 2.0
	for c: Control in [damage_flash, warp_flash, banner, legend, pause_overlay, dialog, map_view, coach, settings_panel, ship_panel, shop_panel]:
		c.position = Vector2.ZERO
		c.size = view_size
	pause_label.size.x = view_size.x


# --- Laufende Zeit ---


## Crew-Karte direkt neben dem Eintrag der Person in der Crew-Liste (nicht über dem Gegner).
func _place_crew_card() -> void:
	var member := crew_card.member
	if not crew_card.visible or not member:
		return
	var idx := state.crew.find(member)
	if idx < 0:
		crew_card.show_member(null)
		return
	var slot := crew_panel.slot()
	var entry_y := crew_panel.position.y + idx * (slot.y + CrewPanel.GAP)
	var y := clampf(entry_y - 2.0, TOP + 2.0, BOTTOM_PANEL_Y - crew_card.size.y - 4.0)
	crew_card.position = Vector2(crew_panel.position.x + slot.x + 4.0, y).floor()
	crew_card.pointer_y = entry_y + slot.y / 2.0 - crew_card.position.y


func _process(delta: float) -> void:
	_time += delta
	ship_button.enabled = _phase == "ruhe" and run.can_refit()
	if not is_equal_approx(resource_bar.position.x, status_bar.position.x + status_bar.size.x + 3):
		_layout()  # Statusanzeige ist gewachsen (Ausbau): Kasten daneben nachrücken, nichts überdecken
	_update_info()
	_place_crew_card()
	enemy_view.show_jump = battle != null and battle.enemy_fleeing
	_update_boss_view()
	_update_teleporter_button()
	enemy_view.sensor_level = state.level("sensoren")
	_update_sound_loops()
	Music.situation(_music_situation())
	if legend.visible or is_paused() or dialog.visible or map_view.visible or _phase == "ende" or _away != null \
			or (cutscene and cutscene.visible) or settings_panel.visible or ship_panel.visible or shop_panel.visible or coach.wants_pause():
		return  # Spiel steht, Befehle gehen trotzdem
	run.run_log.play_time += delta
	delta *= Settings.speed()
	if battle:
		if battle.enemy_hold and (battle.player_has_target() or not coach.current_id() in ["scout", "target"]):
			battle.enemy_hold = false
		battle.update(delta)
		for e in battle.take_events():
			_on_battle_event(e)
		_drones.advance(delta)
	elif _phase != "warp":
		_update_peace(delta)
	_update_explosions(delta)
	_ready_sounds()
	_ambient_effects(ship_view, delta)
	if enemy_view.visible:
		_ambient_effects(enemy_view, delta)
	if enemy and not enemy.is_destroyed() and _phase == "kampf":
		enemy_view.position.y = _enemy_base.y + roundf(sin(_time * 1.3))
	_shake = move_toward(_shake, 0.0, delta * 14.0)
	var shaking: bool = _shake > 0.3 and Settings.get_value("shake")
	world.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)).round() * _shake if shaking else Vector2.ZERO
	_red_flash = move_toward(_red_flash, 0.0, delta * 1.5)
	damage_flash.color = Color(0.89, 0.29, 0.29, _red_flash)


## Ohne Gegner läuft nur das eigene Schiff (Reparatur, Löschen, Heilen, Luft, Sprungantrieb).
func _update_peace(delta: float) -> void:
	state.update(delta)
	for e in state.events:
		e["own_ship"] = true
		_on_battle_event(e)
	state.events.clear()
	if state.is_crew_dead() and run.result == "":
		run.result = "verloren"
		Game.save()
		_show_run_over()


## Geschieht im Gegnerschiff, ohne dass die Sensoren hineinsehen (Reparatur, Löschen, Tote)?
func _hidden_inside(e: Dictionary) -> bool:
	if e.get("own_ship", true) or not enemy_view.state:
		return false
	var room: int = e.get("room", -1)
	if room < 0 and e.has("tile"):
		room = enemy_view.state.layout.room_index_at(Vector2i(Vector2(e.tile).round()))
	return not enemy_view.sees_inside(room)


func _on_battle_event(e: Dictionary) -> void:
	if e.type in ["extinguished", "breach_fixed", "crew_died", "repaired"] and _hidden_inside(e):
		return
	match e.type:
		"target":
			enemy_view.on_target_changed(e.weapon)
			Sfx.play("target_lock" if e.room >= 0 else "power_down")
		"fire_started":
			var pos := _tile_pos(e)
			Sfx.play("fire_start", _side_db(e.own_ship))
			effects.explosion(pos, 0.3)
			if e.own_ship:
				effects.float_text(pos + Vector2(0, -6), Loc.t("FEUER"), Color("#EF9F27"))
		"breach":
			var pos := _tile_pos(e)
			Sfx.play("breach", _side_db(e.own_ship))
			if e.own_ship:
				effects.float_text(pos + Vector2(0, -10), Loc.t("HÜLLENBRUCH"), Color("#85B7EB"))
		"extinguished":
			var pos := _tile_pos(e)
			Sfx.play("extinguish", _side_db(e.own_ship) - 2.0)
			for i in 5:
				effects.puff(pos + Vector2(randf_range(-4, 4), randf_range(-3, 3)), Vector2(randf_range(-4, 4), randf_range(-14, -6)), Color("#A9B0BB"), 0.8, 3.0)
		"breach_fixed":
			Sfx.play("breach_fixed", _side_db(e.own_ship) - 2.0)
			effects.sparkle(_tile_pos(e), Color("#85B7EB"))
		"crew_died":
			var pos := _tile_pos(e)
			Sfx.play("crew_died", _side_db(e.own_ship))
			effects.sparkle(pos, Color("#E24B4A"))
			effects.float_text(pos + Vector2(0, -8), Loc.t("%s gefallen") % e.name, Color("#F7C1C1"))
		"suffocating":
			if e.own_ship:
				_on_suffocating(e)
		"crew_retreat":
			if e.own_ship:
				effects.float_text(_tile_pos(e) + Vector2(0, -8), Loc.t("LUFT!"), HudStyle.COLOR_AIR)
				if _time - _retreat_hint_at > 10.0:
					_retreat_hint_at = _time
					_show_hint(Loc.t("%s: zu wenig Luft, geht raus · hinschicken = bleibt dort") % e.name, 3.5)
		"intruder_died":
			var pos := _tile_pos(e)
			if not e.own_ship:  # Enterer auf dem Gegnerschiff sind immer eigene Leute
				Sfx.play("crew_died", -3.0)
				effects.sparkle(pos, Color("#E24B4A"))
				effects.float_text(pos + Vector2(0, -8), Loc.t("%s gefallen") % e.name, Color("#F7C1C1"))
				return
			Sfx.play("crew_died", _side_db(e.own_ship) - 3.0)
			effects.sparkle(pos, Color("#97C459"))
			effects.float_text(pos + Vector2(0, -8), Loc.t("%s besiegt") % e.name, Color("#C0DD97"))
		"door_broken":
			effects.sparkle(_tile_pos(e), Color("#FAC775"))
			if e.own_ship:
				_red_flash = 0.15
		"fire":
			_on_fire(e)
		"shield":
			var b := effects.take_bolt(e.projectile)
			var view := _defender(e)
			Sfx.play("shield", _side_db(not e.from_player))
			view.flash_shield()
			if not b.is_empty():
				effects.shield_ripple(b.edge, COLOR_SHIELD)
				effects.float_text(b.edge + Vector2(0, -6), Loc.t("SCHILD"), COLOR_SHIELD)
			if not e.from_player:
				_shake = maxf(_shake, 1.5)
		"hit":
			var b := effects.take_bolt(e.projectile)
			var view := _defender(e)
			var pos: Vector2 = b.get("to", view.position + view.room_center(e.room))
			effects.explosion(pos, e.damage)
			effects.float_text(pos + Vector2(0, -8), "-%d" % e.damage, Color("#F7C1C1"))
			if e.get("pierced", false):
				view.flash_shield()
				effects.float_text(pos + Vector2(0, -14), Loc.t("DURCHSCHLAG"), COLOR_SHIELD)
			Sfx.play("hit_hull", _side_db(not e.from_player) + (e.damage - 2) * 1.5)
			if int(e.get("system_damage", 0)) > 0:
				Sfx.play("hit_system", _side_db(not e.from_player) - 2.0)
				view.flash_room(e.room)
				effects.float_text(pos + Vector2(0, 2), Loc.t("SYSTEM"), Color("#FAC775"))
			if not e.from_player:
				_shake = maxf(_shake, 2.5 + e.damage * 1.5)
				_red_flash = 0.12 + 0.05 * e.damage
				_hull_warning()
		"miss":
			var b := effects.take_bolt(e.projectile)
			if not b.is_empty():
				var dir: Vector2 = (b.edge - b.from).normalized()
				effects.stray(b.edge, dir, b.color, b.width)
				Sfx.play("miss", _side_db(not e.from_player))
				effects.float_text(b.edge + Vector2(0, -6), Loc.t("AUSGEWICHEN"), Color("#C4CAD3"))
		"repaired":
			var view := ship_view if e.own_ship else enemy_view
			if e.room >= 0:
				var pos := view.position + view.room_center(e.room)
				effects.sparkle(pos, Color("#5DCAA5"))
				Sfx.play("repaired", _side_db(e.own_ship) - (0.0 if e.own_ship else 4.0))
				if e.own_ship:
					effects.float_text(pos, Loc.t("REPARIERT"), Color("#5DCAA5"))
		"destroyed":
			_on_destroyed(e.own_ship, e.reason)
		"enemy_flee":
			Sfx.play("alarm")
			_show_hint(Loc.t("Gegner lädt den Sprungantrieb! Antrieb oder Cockpit treffen"), 4.0)
		"enemy_jumped":
			_on_enemy_jumped()
		_:
			if not _on_boss_event(e):
				_on_boarding_event(e)


# --- Entern: Enterkommandos, Teleporter, Kaperung ---


## Knopf TELEPORTER: nur im Kampf mit Teleporter. Mit Leuten drüben heißt er ZURÜCKBEAMEN.
## Darunter der Ladestand bzw. was fehlt.
func _update_teleporter_button() -> void:
	var b := battle.boarding if battle and battle.outcome == "" else null
	tele_button.visible = b != null and state.systems.has("teleporter")
	if not tele_button.visible:
		_end_beam_mode()
		return
	if _beam_mode:
		# Wer den Teleporterraum verlassen hat oder gestorben ist, fällt aus der Auswahl
		var there := state.crew_in_teleporter()
		for member in _beam_pick.duplicate():
			if not there.has(member):
				_beam_pick.erase(member)
	tele_button.label = "ZURÜCKBEAMEN" if not state.away.is_empty() else "TELEPORTER"  # i18n
	if b.level() <= 0:
		tele_button.sub = "ohne Energie"  # i18n
	elif b.charge < 1.0:
		tele_button.sub = "%d %%" % floori(b.charge * 100.0)
	elif _beam_mode:
		tele_button.sub = "%d/%d · %s" % [_beam_pick.size(), b.capacity(), Loc.t("Ziel?")]
	else:
		tele_button.sub = "bereit"  # i18n
	tele_button.enabled = b.ready()
	tele_button.blink = _beam_mode
	tele_button.accent = HudStyle.COLOR_SHIELD


func _on_teleporter_pressed() -> void:
	if battle == null or battle.outcome != "":
		return
	var b := battle.boarding
	if _beam_mode:
		_end_beam_mode()
		_show_hint(Loc.t("Teleporter: abgebrochen"))
		Sfx.play("ui_click")
		return
	if not b.ready():
		tele_button.deny()
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Teleporter braucht Energie") if b.level() <= 0 else Loc.t("Teleporter lädt noch (%d %%)") % floori(b.charge * 100.0))
		return
	if not state.away.is_empty():
		var n := battle.beam_back()
		Sfx.play("warp_in", -4.0, 1.4)
		_show_hint(Loc.t("%d zurückgebeamt") % n)
		return
	if state.crew_in_teleporter().is_empty():
		tele_button.deny()
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Erst Crew in den Teleporterraum schicken (bis zu %d)") % b.capacity(), 3.0)
		return
	_beam_mode = true
	_beam_pick = b.beam_party()
	ship_view.select(null)
	ship_view.pick_mode = true
	ship_view.marked = _beam_pick
	Sfx.play("ui_click")
	_show_hint(Loc.t("Leute im Teleporterraum antippen: mit oder nicht · Zielraum am Gegnerschiff antippen"), 4.0)
	if pause_button.auto_pause and not _manual_pause:
		_auto_paused = true
		_apply_pause()


## Teleporter-Auswahl beenden (Rahmen weg, Antippen wählt wieder Figuren).
func _end_beam_mode() -> void:
	_beam_mode = false
	_beam_pick.clear()
	ship_view.pick_mode = false
	ship_view.marked = []


## Teleporter-Auswahl: Person an- oder abwählen (nur wer im Teleporterraum steht).
func _on_beam_pick(member: CrewMember) -> void:
	if not _beam_mode or battle == null:
		return
	if not state.crew_in_teleporter().has(member):
		Sfx.play("ui_deny")
		_show_hint(Loc.t("%s steht nicht im Teleporterraum") % member.display_name, 3.0)
		return
	if _beam_pick.has(member):
		_beam_pick.erase(member)
		Sfx.play("ui_click")
		_show_hint(Loc.t("%s bleibt an Bord") % member.display_name)
		return
	if _beam_pick.size() >= battle.boarding.capacity():
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Der Teleporter beamt höchstens %d Leute") % battle.boarding.capacity(), 3.0)
		return
	_beam_pick.append(member)
	Sfx.play("crew_select")
	_show_hint(Loc.t("%s beamt mit") % member.display_name)


func _beam_to(room: int) -> void:
	var picked := _beam_pick.duplicate()
	_end_beam_mode()
	if _auto_paused:
		_auto_paused = false
		_apply_pause()
	if picked.is_empty():
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Teleporter: niemand ausgewählt"))
		return
	var n := battle.beam_over(room, picked)
	if n <= 0:
		Sfx.play("ui_deny")
		_show_hint(Loc.t("Teleporter: Ziel getarnt") if battle.target_cloaked() else Loc.t("Teleporter: niemand bereit"))
		return
	Sfx.play("warp_out", -4.0, 1.4)
	_show_hint(Loc.t("%d an Bord des Gegners: kämpfen und sabotieren selbstständig · antippen und Raum wählen gibt Befehle") % n, 4.0)


## Eigene Person drüben angetippt: Der nächste Tipp auf einen Gegnerraum schickt sie dorthin.
func _on_away_selected(member: CrewMember) -> void:
	if member:
		Sfx.play("crew_select")
		ship_view.select(null)
		weapon_panel.select(-1)
		_show_hint(Loc.t("%s: Raum am Gegnerschiff antippen, dort bleiben und kämpfen") % member.display_name, 3.0)
	_on_order_selection(0 if member else -1)


## Eigene Crew beginnt zu ersticken (ohne gerade hinauszugehen): Raum blinkt violett, Alarm,
## Hinweis und im Kampf Auto-Pause wie bei der Enterwarnung.
func _on_suffocating(e: Dictionary) -> void:
	ship_view.warn_room(e.room, 2.0, HudStyle.COLOR_AIR)
	Sfx.play("alarm")
	_show_hint(Loc.t("%s erstickt! Leck flicken, Schleuse zu oder rausschicken") % e.name, 4.0)
	if _phase == "kampf" and pause_button.auto_pause and not _manual_pause and not _auto_paused:
		_auto_paused = true
		_apply_pause()


func _on_boarding_event(e: Dictionary) -> void:
	match e.type:
		"boarding_warning":
			ship_view.warn_room(e.room, Boarding.WARNING_TIME)
			Sfx.play("alarm")
			_red_flash = maxf(_red_flash, 0.2)
			var room_name := Loc.t(state.layout.rooms[e.room].name)
			if Codex.discover(Codex.KIND_TECH, "entern"):
				_show_hint(Loc.t("Enterkommando auf dem Weg in: %s! Crew hinschicken, Tür zu oder Schleuse auf · Neu im Lexikon") % room_name, 5.0)
			else:
				_show_hint(Loc.t("Enterkommando auf dem Weg in: %s!") % room_name, 3.0)
			if pause_button.auto_pause and not _manual_pause and not _auto_paused:
				_auto_paused = true
				_apply_pause()
		"boarded":
			var center := ship_view.position + ship_view.room_center(e.room)
			Sfx.play("warp_in", -4.0, 1.3)
			effects.sparkle(center, Color("#E24B4A"))
			effects.float_text(center + Vector2(0, -10), Loc.t("ENTERER"), Color("#F7C1C1"))
		"sabotage":
			var view := ship_view if e.own_ship else enemy_view
			view.flash_room(e.room)
			Sfx.play("hit_system", _side_db(e.own_ship) - 4.0)
			effects.float_text(_tile_pos(e) + Vector2(0, -10), Loc.t("SABOTAGE"), Color("#EF9F27"))
		"beamed":
			if e.to_enemy:
				effects.sparkle(enemy_view.position + enemy_view.room_center(e.room), Color("#C7B5F0"))
		"away_died":
			_show_hint(Loc.t("%s ist auf dem Gegnerschiff gefallen") % e.name, 3.0)
		"away_danger":
			Sfx.play("alarm")
			_show_hint(Loc.t("Gegnerhülle kritisch: Außenteam zurückbeamen!"), 4.0)
		"self_destruct":
			Sfx.play("alarm")
			_show_hint(Loc.t("Selbstzerstörung in %d s! Außenteam zurückbeamen") % int(e.time), 5.0)
		"boarders_returned":
			Sfx.play("warp_in", -4.0, 1.3)
			_show_hint(Loc.t("Die Enterer haben genug Schaden angerichtet und beamen zurück"), 3.0)
		"intruders_surrender":
			_show_hint(Loc.t("Die Enterer an Bord ergeben sich"), 3.0)
		"away_lost":
			_show_hint(Loc.t("Verloren auf dem Gegnerschiff: %s") % ", ".join(e.names), 4.0)
		"bot_destroyed":
			effects.sparkle(_tile_pos(e), Color("#85B7EB"))
			effects.float_text(_tile_pos(e) + Vector2(0, -8), Loc.t("BOT ZERSTÖRT"), Color("#85B7EB"))


## Ereignisse am Gegnerschiff etwas leiser als am eigenen.
func _side_db(own_ship: bool) -> float:
	return 0.0 if own_ship else -3.0


## Warnton, wenn die eigene Hülle kritisch wird (höchstens alle paar Sekunden).
func _hull_warning() -> void:
	if state.max_hull <= 0 or state.hull <= 0:
		return
	if float(state.hull) / state.max_hull <= HULL_ALARM and _time - _hull_alarm_at > 6.0:
		_hull_alarm_at = _time
		Sfx.play("hull_low", 0.0, 1.0, 0.0)


## Kurze Signale: Waffe geladen (im Kampf), Sprungantrieb bereit.
func _ready_sounds() -> void:
	if battle and battle.outcome == "":
		_weapons_ready.resize(state.weapons.size())
		for i in state.weapons.size():
			var charged := state.weapons[i].is_ready()
			if charged and not _weapons_ready[i]:
				Sfx.play("weapon_ready")
			_weapons_ready[i] = charged
	var jump := state.jump_ready()
	if jump and not _jump_was_ready and _phase in ["ruhe", "kampf"]:
		Sfx.play("jump_ready")
	_jump_was_ready = jump


## Dauerklänge: Brummen des Schiffs, Prasseln je nach Zahl der Brände (eigene lauter).
func _update_sound_loops() -> void:
	var fires := float(state.fires.size())
	if enemy and enemy_view.visible:
		fires += enemy.fires.size() * 0.4
	Sfx.loop("fire_loop", 0.0 if _phase == "ende" else minf(fires / 3.0, 1.0) * 0.9)


## Weltposition einer Kachel aus einem Schiffs-Ereignis (tile, own_ship).
func _tile_pos(e: Dictionary) -> Vector2:
	var view := ship_view if e.own_ship else enemy_view
	return view.position + view.state.layout.tile_center(Vector2(e.tile))


## Laufende Kleinsteffekte: Rauch über Feuer, Luft aus Lecks und offenen Schleusen.
func _ambient_effects(view: ShipView, delta: float) -> void:
	var ship := view.state
	if ship == null or ship.is_destroyed() or not view.visible:
		return
	for t: Vector2i in ship.fires:
		if randf() < delta * 4.0:
			var p := view.position + ship.layout.tile_center(Vector2(t)) + Vector2(randf_range(-4, 4), -4)
			effects.puff(p, Vector2(randf_range(-3, 3), randf_range(-12, -6)), Color("#424A56"), 1.0, 3.0)
	for t: Vector2i in ship.breaches:
		var o: float = ship.oxygen[ship.layout.room_index_at(t)]
		if randf() < delta * 10.0 * o:
			var p := view.position + ship.layout.tile_center(Vector2(t))
			effects.puff(p, Vector2.from_angle(randf() * TAU) * randf_range(8, 20), Color("#D3E6F8", 0.8), 0.5)
	for member in ship.crew:
		# Gegnerschiff: Löschen, Reparieren und Heilen nur, wenn man hineinsehen kann (Sensoren)
		if view.hostile and not view.sees_inside(ship.layout.room_index_at(member.current_tile())):
			continue
		var pos := view.position + ship.layout.tile_center(member.tile_position())
		match member.activity:
			"loeschen":
				if randf() < delta * 30.0:
					var target := view.position + ship.layout.tile_center(Vector2(member.activity_tile))
					var dir := (target - pos).normalized() if target != pos else Vector2.UP
					var v := dir.rotated(randf_range(-0.35, 0.35)) * randf_range(30, 55)
					effects.puff(pos + dir * 4.0, v, Color("#E6EAF0", 0.9), 0.35)
			"reparieren", "flicken":
				if randf() < delta * 14.0:
					var spot := pos + Vector2(member.facing) * 6.0
					var c := Color("#FDE6BF") if randf() < 0.5 else Color("#FAC775")
					effects.puff(spot, Vector2(randf_range(-25, 25), randf_range(-35, -10)), c, 0.25)
			"heilen":
				if randf() < delta * 6.0:
					effects.puff(pos + Vector2(randf_range(-5, 5), 2), Vector2(0, randf_range(-14, -8)), Color("#97C459"), 0.8)
	for i in ship.airlock_open.size():
		if not ship.airlock_open[i]:
			continue
		var o: float = ship.oxygen[ship.layout.room_index_at(ship.layout.airlocks[i].tile)]
		if randf() < delta * 40.0 * maxf(o, 0.05):
			var dir := Vector2(ship.layout.airlocks[i].dir)
			var p := view.position + view.airlock_point(i)
			var v := (dir.rotated(randf_range(-0.5, 0.5))) * randf_range(20, 45) * (0.4 + o)
			effects.puff(p, v, Color("#D3E6F8", 0.9), 0.7)


func _on_enemy_room(room: int) -> void:
	if battle == null:
		return
	if _beam_mode:
		_beam_to(room)
		return
	var away_member := enemy_view.selected
	if away_member != null:
		enemy_view.select(null)
		_on_order_selection(-1)
		if battle.order_away(away_member, room):
			Sfx.play("crew_order")
			enemy_view.flash_room(room)
			_show_hint(Loc.t("%s geht dorthin und bleibt") % away_member.display_name)
		else:
			Sfx.play("ui_deny")
			_show_hint(Loc.t("Dorthin kommt %s nicht") % away_member.display_name)
		return
	if not enemy_view.can_see_rooms():
		_show_hint(Loc.t("Unbekannter Raum · mit Energie in den Sensoren erkennst du die Systeme"), 3.0)
	else:
		var r: Dictionary = battle.enemy.layout.rooms[room]
		_show_hint(Loc.t("Ziel: %s") % Loc.t(r.name))
	var idx := weapon_panel.selected
	if idx >= 0:
		battle.set_weapon_target(idx, -1 if state.weapons[idx].target == room else room)
		weapon_panel.select(-1)
	else:
		battle.set_all_targets(room)


func _on_hatch_toggled(kind: String, open: bool) -> void:
	if kind == "airlock":
		Sfx.play("airlock_open" if open else "airlock_close")
	else:
		Sfx.play("door_open" if open else "door_close")
	if kind == "airlock":
		_show_hint(Loc.t("Luftschleuse ") + (Loc.t("offen – Raum verliert Luft") if open else Loc.t("geschlossen")))
	else:
		_show_hint(Loc.t("Tür ") + (Loc.t("offen") if open else Loc.t("geschlossen")))


func _on_system_tapped(system: String, changed: bool) -> void:
	var sys := state.get_system(system)
	var text := Loc.t("%s: %s · Energie %d/%d") % [SystemInfo.display_name(system), SystemInfo.describe(system), sys.power, sys.usable()]
	if system == "schilde":
		var layers := state.max_shield_layers()
		text += " · " + (Loc.t("1 Schicht") if layers == 1 else Loc.t("%d Schichten") % layers)
		if sys.power % 2 == 1:
			text += Loc.t(" (1 Balken fehlt zum Paar)")
	if not changed:
		text += " · " + (Loc.t("kein Reaktor frei") if state.power_free() <= 0 and sys.power < sys.usable() else Loc.t("nichts zu ändern"))
	_show_hint(text)


func _show_hint(text: String, duration := 2.0) -> void:
	_hint = text
	_hint_until = _time + duration


func _defender(e: Dictionary) -> ShipView:
	return enemy_view if e.from_player else ship_view


func _on_fire(e: Dictionary) -> void:
	var attacker := ship_view if e.from_player else enemy_view
	var defender := enemy_view if e.from_player else ship_view
	var ship := state if e.from_player else enemy
	var weapon: Weapon = ship.weapons[e.weapon] if e.weapon >= 0 and e.weapon < ship.weapons.size() else null
	var from := attacker.position + attacker.mount_point()
	if weapon == null:  # Jäger-Drohne der Hornisse oder Waffe nach einem Phasenwechsel weg
		_drones.advance(0.0)  # Schuss erkennen, bevor er gezeichnet wird
		var drone := _drones.last_shot_point()
		if drone != Vector2.INF and not e.from_player:
			from = attacker.position + drone
		else:
			from = attacker.position + attacker.mount_point() + Vector2(-18, -26 + 52 * (e.projectile % 2))
	var jitter := Vector2(randf_range(-5, 5), randf_range(-5, 5))
	var to := defender.position + defender.room_center(e.room) + jitter
	var ellipse := defender.shield_ellipse()
	var edge := _ellipse_entry(from, to, defender.position + ellipse[0], ellipse[1])
	var color := COLOR_PLAYER_BOLT if e.from_player else COLOR_ENEMY_BOLT
	var width := 1.0 + float((weapon.damage if weapon else 1) - 1)
	effects.add_bolt(e.projectile, from, edge, to, color, width)
	effects.muzzle(from, (edge - from).normalized(), color)
	var sound: String = WEAPON_SOUNDS.get(weapon.id if weapon else "", "laser_pulse")
	if e.from_player:
		Sfx.play(sound)
	else:
		Sfx.play(sound, -4.0, 0.88)
	if e.from_player:
		weapon_panel.flash_fired(e.weapon)


## Punkt, an dem die Strecke from→to in die Ellipse eintritt (Schildblase).
func _ellipse_entry(from: Vector2, to: Vector2, center: Vector2, radius: Vector2) -> Vector2:
	var a := (from - center) / radius
	var d := (to - from) / radius
	var qa := d.dot(d)
	var qb := 2.0 * a.dot(d)
	var qc := a.dot(a) - 1.0
	var disc := qb * qb - 4.0 * qa * qc
	if qc <= 0.0 or disc < 0.0 or qa == 0.0:
		return from.lerp(to, 0.7)  # Start liegt schon in der Blase
	var t := (-qb - sqrt(disc)) / (2.0 * qa)
	return from.lerp(to, clampf(t, 0.0, 1.0))


## Schiff zerstört: Explosionskette über alle Räume, danach ausblenden und Ergebnis zeigen.
func _on_destroyed(own_ship: bool, reason: String) -> void:
	_manual_pause = false
	_auto_paused = false
	_apply_pause()
	ship_view.select(null)
	weapon_panel.select(-1)
	var outcome := battle.outcome
	if reason == "crew":
		var tween := create_tween()
		tween.tween_interval(1.0)
		tween.tween_callback(_battle_over.bind(outcome, reason))
		return
	var view := ship_view if own_ship else enemy_view
	Sfx.play("ship_explode", 0.0 if own_ship else -1.0, 1.0, 0.0)
	var rooms := view.state.layout.rooms.size()
	for i in 10:
		var pos := view.position + view.room_center(randi() % rooms) + Vector2(randf_range(-8, 8), randf_range(-8, 8))
		_explosion_queue.append({"delay": i * 0.14 + randf() * 0.05, "pos": pos, "strength": 1.5 + randf() * 1.5})
	_shake = 5.0
	var tween := create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(view, "modulate", Color(1, 1, 1, 0), 0.6)
	tween.tween_callback(_battle_over.bind(outcome, reason))


## Gegner springt weg: Blase, Aufleuchten, nach rechts davon. Danach Ruhe ohne Beute.
func _on_enemy_jumped() -> void:
	_manual_pause = false
	_auto_paused = false
	_apply_pause()
	ship_view.select(null)
	weapon_panel.select(-1)
	var e := enemy_view.shield_ellipse()
	Sfx.play("warp_out", -4.0, 1.12, 0.0)
	effects.warp_bubble(enemy_view, e[0], e[1], WARP_OUT * 0.6, true)
	var tween := create_tween()
	tween.tween_property(enemy_view, "modulate", Color(1.6, 1.7, 2.0, 1.0), WARP_OUT * 0.5)
	tween.tween_property(enemy_view, "position", _enemy_base + Vector2(get_viewport_rect().size.x, 0), WARP_OUT * 0.5) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		enemy_view.modulate = Color.WHITE
		_battle_over("gegner_entkommen", ""))


func _update_explosions(delta: float) -> void:
	for x in _explosion_queue:
		x.delay -= delta
		if x.delay <= 0.0:
			effects.explosion(x.pos, x.strength)
			_shake = maxf(_shake, 2.0)
	_explosion_queue = _explosion_queue.filter(func(x): return x.delay > 0.0)


## Kampf vorbei: Ergebnis in den Run, dann Ruhe (Sieg) oder Run-Ende (Niederlage).
## Nach einem Sieg muss nichts bestätigt werden: Das Banner blendet von selbst aus.
func _battle_over(outcome: String, reason: String) -> void:
	var name := Loc.t(enemy.layout.display_name) if enemy else ""
	var was_boss := run.is_boss_battle()
	_tut_won = _tut_won or outcome in ["sieg", "gekapert"]
	run.finish_battle(outcome, enemy.all_weapon_ids() if enemy else [])
	_end_beam_mode()
	_end_battle()
	Game.save()
	if run.result == "verloren":
		_show_run_over()
		return
	var text := (Loc.t("Sieg – %s zerstört") % name) if reason == "hull" else Loc.t("Sieg – Besatzung ausgeschaltet")
	if outcome == "gegner_entkommen":
		text = Loc.t("%s ist entkommen – keine Beute") % name
	elif outcome == "gekapert":
		text = Loc.t("Gekapert – %s gehört euch") % name
		if Codex.discover(Codex.KIND_TECH, "kaperung"):
			text += "\n" + Loc.t("Neu im Lexikon: ") + Loc.t("Kaperung")
	if was_boss and outcome in ["sieg", "gekapert"]:
		_boss_defeated()
	if run.result == "geschafft":
		_show_run_over()
		return
	if not run.dialog.is_empty():  # Finale an Haven Prime
		_phase = "ruhe"
		_show_run_dialog()
		Sfx.play("dialog_open")
		return
	if run.last_reward != "":
		text += "\n" + Loc.t("Beute: ") + run.last_reward
	if run.sector_cleared and was_boss:
		_enter_node()  # Banner „Sektor geschafft“, weiter mit eigenem Sprung
		return
	_phase = "ruhe"
	if not run.needs_battle():
		text += "\n" + Loc.t("Crew repariert · dann SPRUNG")
	_show_banner_text(text, VICTORY_BANNER)
	if outcome in ["sieg", "gekapert"]:
		Sfx.play("victory", 0.0, 1.0, 0.0)
	if run.last_reward != "":
		get_tree().create_timer(0.9).timeout.connect(func() -> void: Sfx.play("reward"))
	if run.needs_battle():
		_start_battle()  # z. B. die Jäger am Boss-Ausgang besiegt: jetzt wartet der Boss


## Banner, das von selbst wieder ausblendet (Antippen schließt es früher).
func _show_banner_text(text: String, seconds: float) -> void:
	banner.text = text
	banner.visible = true
	banner.modulate = Color(1, 1, 1, 0)
	_can_leave_at = -1.0
	var tween := create_tween()
	tween.tween_property(banner, "modulate", Color.WHITE, 0.3)
	tween.tween_interval(seconds)
	tween.tween_property(banner, "modulate", Color(1, 1, 1, 0), 0.5)
	tween.tween_callback(func() -> void:
		if _phase != "ende":
			banner.visible = false)


## Run vorbei: Banner bleibt, Antippen führt ins Hauptmenü.
func _show_run_over() -> void:
	_phase = "ende"
	coach.visible = false
	_end_battle()
	var text := ""
	Sfx.loop("fire_loop", 0.0)
	Sfx.play("run_complete" if run.result == "geschafft" else "defeat", 0.0, 1.0, 0.0)
	if run.result == "geschafft":
		text = _ending_text()
		if run.ending != "":
			_play_cutscenes(["ende_" + run.ending])
	else:
		text = Loc.t("Schiff verloren") if state.is_destroyed() else Loc.t("Die ganze Crew ist tot")
		text += "\n" + Loc.t("Sektor %d, %d Sprünge insgesamt") % [run.sector, run.total_jumps]
	text += _run_log_summary()
	banner.text = text + "\n" + Loc.t("Tippen: Hauptmenü")
	banner.visible = true
	banner.modulate = Color(1, 1, 1, 0)
	create_tween().tween_property(banner, "modulate", Color.WHITE, 0.4)
	_can_leave_at = _time + 0.8
	if _log_file != "":
		_show_log_button()
		if not RunShare.asked():
			_show_share_question()


## Knopf über dem Ende-Banner (eigener Knoten danach, damit er das Antippen vor dem Banner bekommt).
func _show_log_button() -> void:
	if log_button == null:
		log_button = HudButton.new()
		$HUD.add_child(log_button)
		$HUD.move_child(log_button, banner.get_index() + 1)
		log_button.pressed.connect(_on_log_button)
	log_button.label = Loc.t("PROTOKOLL KOPIEREN")
	log_button.accent = HudStyle.COLOR_TEXT
	log_button.size = Vector2(HudStyle.text_width(log_button.label) + 16.0, 22)
	var view_size := get_viewport_rect().size
	log_button.position = Vector2(((view_size.x - log_button.size.x) / 2.0), view_size.y - log_button.size.y - 6).floor()
	log_button.visible = true


func _on_log_button() -> void:
	if RunLog.copy_to_clipboard(_log_file):
		Sfx.play("ui_click")
		log_button.label = Loc.t("KOPIERT – IM CHAT EINFÜGEN")
		log_button.accent = HudStyle.COLOR_OK
	else:
		log_button.label = Loc.t("KOPIEREN FEHLGESCHLAGEN")
		log_button.accent = HudStyle.COLOR_WARN
		log_button.deny()
	log_button.size.x = HudStyle.text_width(log_button.label) + 16.0
	log_button.position.x = floorf((get_viewport_rect().size.x - log_button.size.x) / 2.0)


## Run-Protokoll abschließen und die größten Verluste für das Ende-Banner zusammenfassen.
func _run_log_summary() -> String:
	var file := run.finish_log(not Game.tutorial)
	_log_file = file
	var lines := run.run_log.biggest_losses(3)
	var text := ""
	if not lines.is_empty():
		text += "\n" + Loc.t("Größte Verluste: ") + " · ".join(lines)
	if file != "":
		text += "\n" + Loc.t("Protokoll: %s") % file.get_file()
		if RunShare.enabled():
			RunUpload.flush()
			text += " · " + Loc.t("wird anonym geteilt")
		elif not RunShare.asked():
			text += "\n" + Loc.t("Protokolle anonym teilen? Hilft beim Balancing (ohne Namen, ohne Geräte-ID).")
	return text


## Zwei Knöpfe über dem Protokoll-Knopf: TEILEN / NICHT TEILEN. Später in den Einstellungen änderbar.
func _show_share_question() -> void:
	for b in share_buttons:
		b.queue_free()
	share_buttons.clear()
	var labels := [[Loc.t("ANONYM TEILEN"), HudStyle.COLOR_OK, true], [Loc.t("NICHT TEILEN"), HudStyle.COLOR_DIM, false]]
	var total := 0.0
	for l: Array in labels:
		total += HudStyle.text_width(l[0]) + 16.0
	total += 6.0
	var x := floorf((get_viewport_rect().size.x - total) / 2.0)
	for l: Array in labels:
		var b := HudButton.new()
		$HUD.add_child(b)
		$HUD.move_child(b, banner.get_index() + 1)
		b.label = l[0]
		b.accent = l[1]
		b.size = Vector2(HudStyle.text_width(b.label) + 16.0, 22)
		b.position = Vector2(x, log_button.position.y - 26.0)
		x += b.size.x + 6.0
		var yes: bool = l[2]
		b.pressed.connect(_on_share_answer.bind(yes))
		share_buttons.append(b)


func _on_share_answer(yes: bool) -> void:
	Sfx.play("ui_click")
	RunShare.set_consent(yes, _log_file)
	for b in share_buttons:
		b.queue_free()
	share_buttons.clear()
	if yes:
		RunUpload.flush()
	var lines := banner.text.split("\n")
	var ask := Loc.t("Protokolle anonym teilen? Hilft beim Balancing (ohne Namen, ohne Geräte-ID).")
	var answer := Loc.t("Danke! Protokolle werden anonym geteilt.") if yes else Loc.t("Nicht geteilt. Änderbar in den Einstellungen.")
	for i in lines.size():
		if lines[i] == ask:
			lines[i] = answer
	banner.text = "\n".join(lines)


func _on_banner_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if _phase == "ende":
		if _can_leave_at >= 0.0 and _time >= _can_leave_at:
			Sfx.play("ui_click")
			if Game.tutorial:
				Game.end_tutorial()
				return
			Game.run = null
			Game.to_title()
		return
	banner.visible = false  # Banner wegtippen


## Antippen in der Crew-Liste wählt die Person und zeigt ihre Karte. Ist sie schon (übers Schiff)
## gewählt, aber ohne Karte, kommt nur die Karte dazu; erneutes Antippen hebt die Auswahl auf.
func _on_crew_selected(member: CrewMember) -> void:
	if _beam_mode:
		_on_beam_pick(member)
		return
	if member == ship_view.selected and _card_member != member:
		_card_member = member
		_show_card()
		return
	_card_member = null if member == ship_view.selected else member
	ship_view.select(_card_member)


## Die Crew-Infos erscheinen nur bei Auswahl über die Crew-Liste, nicht beim Antippen im Schiff.
func _on_selection_changed(member: CrewMember, _room_idx: int) -> void:
	if member and member != crew_panel.selected:
		Sfx.play("crew_select")
	crew_panel.selected = member
	if member != _card_member:
		_card_member = null
	_show_card()
	_on_order_selection(0 if member else -1)
	_update_info()


## Breite Liste: Infokasten unter dem Eintrag. Schmale Liste (nur Porträts): Karte daneben.
func _show_card() -> void:
	crew_panel.expanded = _card_member
	crew_card.show_member(_card_member if crew_panel.compact else null)


func _update_info() -> void:
	if _time < _hint_until:
		info.text = _hint
		return
	if is_paused() and ship_view.selected == null and weapon_panel.selected < 0:
		info.text = Loc.t("Pause: Befehle geben, dann Pause-Knopf oder Leertaste")
		return
	if weapon_panel.selected >= 0:
		info.text = Loc.t("Waffe %d: Gegnerraum antippen (gleicher Raum = Ziel aufheben)") % (weapon_panel.selected + 1)
		return
	var member := ship_view.selected
	if not member:
		var ordered := ship_view.last_order
		var room := ship_view.focused_room
		if ordered and ordered.is_moving():
			info.text = "%s » %s" % [ordered.display_name, Loc.t(state.layout.rooms[state.layout.room_index_at(ordered.destination())].name)]
		elif room >= 0:
			var system: String = state.layout.rooms[room].system
			info.text = Loc.t(state.layout.rooms[room].name)
			if SystemInfo.describe(system) != "" and system != "":
				info.text += ": " + SystemInfo.describe(system)
			elif system == "" and state.layout.rooms[room].size == Vector2i(2, 2):
				info.text += ": " + SystemInfo.describe("")
		elif _phase == "kampf" and battle != null:  # nach dem Sieg kurz ohne Kampf (etwa während einer Zwischensequenz)
			info.text = Loc.t("Gegnerraum: alle Waffen zielen · Waffenkarte: einzeln") if not battle.player_has_target() else Loc.t("Energie: antippen +1, halten −1 · ? = Symbole")
		elif _phase == "ruhe":
			var left := run.ship_damage_count()
			if run.sector_cleared and state.jump_ready() and run.fuel >= run.jump_cost():
				info.text = Loc.t("Sektor geschafft · SPRUNG antippen: weiter in Sektor %d") % (run.sector + 1)
			elif left > 0:
				info.text = Loc.t("Noch %d %s · Crew in beschädigte Räume schicken") % [left, Loc.t("Schaden") if left == 1 else Loc.t("Schäden")]
			elif state.jump_ready():
				info.text = Loc.t("Antrieb bereit · SPRUNG antippen und Ziel wählen")
			elif state.level("antrieb") <= 0:
				info.text = Loc.t("Antrieb ohne Energie · kein Sprung möglich")
			elif state.operator_of_system("cockpit") == null:
				info.text = Loc.t("Cockpit leer · kein Sprung möglich")
			elif state.level("cockpit") <= 0:
				info.text = Loc.t("Cockpit zerstört · erst reparieren, dann Sprung")
			else:
				info.text = Loc.t("Antrieb lädt · mehr Energie im Antrieb lädt schneller")
		else:
			info.text = ""
		return
	if member == _card_member and not crew_panel.compact:
		info.text = _traits_text(member)
		return
	var target_room := state.layout.room_index_at(member.destination())
	var room_data: Dictionary = state.layout.rooms[target_room]
	var text := "%s » %s" % [member.display_name, Loc.t(room_data.name)] if member.is_moving() else "%s · %s" % [member.display_name, Loc.t(room_data.name)]
	if member.activity != "":
		text += " · " + Loc.t(ActivityIcons.NAMES.get(member.activity, ""))
	text += Loc.t(" · freie Kachel antippen = hinschicken")
	info.text = text


## Stärken und Schwächen der Spezies für die Infozeile. Passt nicht alles hinein,
## wechseln sich die Teile alle paar Sekunden ab.
func _traits_text(member: CrewMember) -> String:
	var pages: Array[String] = []
	var line := ""
	for t: String in Species.traits(member.species):
		var next := t if line == "" else line + " · " + t
		if line != "" and HudStyle.text_width(Species.display_name(member.species) + ": " + next) > info.size.x - 4:
			pages.append(line)
			line = t
		else:
			line = next
	if line != "":
		pages.append(line)
	if pages.is_empty():
		return member.display_name
	return Species.display_name(member.species) + ": " + pages[int(_time / 3.0) % pages.size()]


# --- Bosse: eigener Kniff je Sektor (BossMechanic), Finale ---


## Bosskampf: Kniff einrichten. Liefert den Funkspruch des Bosses ("" bei anderen Kämpfen).
func _setup_boss_battle() -> String:
	enemy_view.modulate = Color.WHITE  # falls der letzte Kampf getarnt endete
	_drones.setup(null, enemy_view)
	if not run.is_boss_battle():
		return ""
	var b := run.boss_def()
	battle.setup_boss(b.get("mechanic", {}))
	if battle.boss and battle.boss.kind == BossMechanic.CARRIER:
		_drones.setup(battle.boss, enemy_view)
	var intro := str(b.get("intro", ""))
	return Loc.t(intro) if intro != "" else ""


## Banner nach dem Boss: Name des Bosses statt eines festen Texts.
func _sector_cleared_text() -> String:
	var name := Loc.t(str(Codex.ship(str(run.boss_def().get("ship", ""))).get("name", "")))
	if name == "":
		return Loc.t("Ausgang erreicht – Sektor %d geschafft") % run.sector
	return Loc.t("%s besiegt – Sektor %d geschafft") % [name, run.sector]


## Boss besiegt: Story-Fragment fürs Lexikon (data/story.json).
func _boss_defeated() -> void:
	var story := str(run.boss_def().get("story", ""))
	if story != "" and Codex.discover(Codex.KIND_STORY, story):
		_show_hint(Loc.t("Neu im Lexikon: ") + Loc.t(str(Codex.story(story).get("title", ""))), 4.0)
	var scenes := ["boss_" + str(run.boss_def().get("id", ""))]
	if not run.dialog.is_empty() and run.events.get_event(str(run._ctx.get("id", ""))).get("pool", "") == "finale":
		scenes.append("finale")  # Haven Prime: vor der Entscheidung
	_play_cutscenes(scenes)


## Text am Run-Ende nach dem Finale (je Ende) bzw. ohne Finale.
func _ending_text() -> String:
	match run.ending:
		"konkordat":
			Codex.discover(Codex.KIND_STORY, "ende_konkordat")
			return Loc.t("Ende: Alle Stimmen\nDer Kristall gehört jetzt allen. Ssael Varen hätte es so gewollt.")
		"zerstoert":
			Codex.discover(Codex.KIND_STORY, "ende_zerstoert")
			return Loc.t("Ende: Niemandes Kern\nDer Kristall ist zerstört. Kein Faltkern wird nachgebaut.")
		"anklage":
			Codex.discover(Codex.KIND_STORY, "ende_anklage")
			return Loc.t("Ende: Die Namen der Welten\nHal-Imre steht vor dem Rat. Die Gefalteten dürfen gehen.")
	return Loc.t("Alle %d Sektoren geschafft!\nDie Jäger haben das Nachsehen.") % RunState.HUNT_SECTORS


## Tarnung: Schleier flimmert halb durchsichtig.
func _update_boss_view() -> void:
	if battle == null or battle.boss == null or _phase != "kampf":
		return
	if battle.boss.cloaked:
		enemy_view.modulate = Color(0.75, 0.8, 1.0, 0.25 + 0.12 * sin(_time * 23.0))
	elif enemy_view.modulate.a < 1.0:
		enemy_view.modulate = Color.WHITE


## Ereignisse der Boss-Kniffe; falsch, wenn es keins ist.
func _on_boss_event(e: Dictionary) -> bool:
	match e.type:
		"boss_phase":
			Sfx.play("alarm")
			enemy_view.flash_shield()
			if str(e.text) != "":
				_show_hint(Loc.t(str(e.text)), 4.0)
		"cloak":
			Sfx.play("warp_out" if e.on else "warp_in", -6.0, 1.5)
			if e.on:
				_show_hint(Loc.t("Schleier tarnt sich: Waffen halten das Feuer"), 3.0)
		"drone_launched":
			Sfx.play("alarm", -4.0)
			var pos := enemy_view.position + (enemy_view.room_center(e.room) if e.room >= 0 else enemy_view.mount_point())
			effects.sparkle(pos, Color("#FAC775"))
			effects.float_text(pos + Vector2(0, -10), Loc.t("JÄGER-DROHNE"), Color("#FAC775"))
			_show_hint(Loc.t("Jäger-Drohne gestartet · Hangar zerstören schaltet alle Drohnen ab"), 3.0)
		"drone_gone":
			pass
		"hangar_down":
			var pos := enemy_view.position + enemy_view.room_center(e.room)
			effects.explosion(pos, 2)
			effects.float_text(pos + Vector2(0, -10), Loc.t("HANGAR ZERSTÖRT"), Color("#C0DD97"))
			if int(e.get("drones", 0)) > 0:
				_drones.advance(0.0)  # abgeschaltete Drohnen sofort abstürzen lassen
				_show_hint(Loc.t("Hangar zerstört: alle Drohnen abgeschaltet, bis die Crew ihn ganz repariert"), 3.0)
			else:
				_show_hint(Loc.t("Hangar zerstört: keine Drohnen, bis die Crew ihn ganz repariert"), 3.0)
		"hangar_up":
			Sfx.play("alarm", -6.0)
			var pos := enemy_view.position + enemy_view.room_center(e.room)
			effects.float_text(pos + Vector2(0, -10), Loc.t("HANGAR REPARIERT"), Color("#FAC775"))
			_show_hint(Loc.t("Der Hangar ist repariert: wieder Drohnen!"), 3.0)
		"fold":
			Sfx.play("warp_in", -2.0, 0.6)
			enemy_view.flash_shield()
			effects.warp_bubble(enemy_view, enemy_view.shield_ellipse()[0], enemy_view.shield_ellipse()[1], 0.6, false)
			if e.first:
				_show_hint(Loc.t("Der Faltkern zündet: Schilde voll, die Systeme liegen jetzt in anderen Räumen!"), 5.0)
			else:
				_show_hint(Loc.t("Das Flaggschiff faltet sich erneut: Ziele prüfen"), 3.0)
		_:
			return false
	return true
