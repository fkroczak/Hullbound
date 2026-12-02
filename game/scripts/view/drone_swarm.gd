class_name DroneSwarm
extends Node2D
## Jäger-Drohnen der Hornisse als eigene Figuren: starten aus dem Hangar, schweben vor dem
## Trägerschiff, blitzen bei jedem Schuss und fliegen ab, wenn ihre Schüsse aufgebraucht sind.
## Fällt der Hangar aus, verlieren sie die Steuerung: dunkel, taumelnd nach unten weg.
## Reine Darstellung von BossMechanic.drones; Kind der gegnerischen ShipView (deren Koordinaten).

const TEXTURE := preload("res://assets/ships/jaeger_drohne.png")
const LAUNCH_TIME := 0.8
const LEAVE_TIME := 0.9
const FLASH_TIME := 0.15
const MAX_SLOTS := 3

var mechanic: BossMechanic
var view: ShipView
## {ref (Drohne aus mechanic.drones), slot, pos, from, t, leaving, dead, shots, flash}
var _visuals: Array[Dictionary] = []
var _last_shot := Vector2.INF
var _time := 0.0


func setup(m: BossMechanic, v: ShipView) -> void:
	mechanic = m
	view = v
	_visuals.clear()
	_last_shot = Vector2.INF


## Mündung der Drohne, die zuletzt geschossen hat (Koordinaten der ShipView), sonst INF.
func last_shot_point() -> Vector2:
	return _last_shot


## Spielzeit weiterzählen (nur wenn der Kampf läuft, damit die Drohnen in der Pause stehen).
func advance(delta: float) -> void:
	_time += delta
	if mechanic == null:
		return
	for d: Dictionary in mechanic.drones:
		if _visual_of(d).is_empty():
			var hangar := mechanic.hangar_room()
			var from := view.room_center(hangar) if hangar >= 0 else view.mount_point()
			_visuals.append({"ref": d, "slot": _free_slot(), "pos": from, "from": from, "t": 0.0,
				"leaving": false, "dead": false, "shots": int(d.shots), "flash": 0.0})
	for v in _visuals:
		v.t += delta
		v.flash = maxf(0.0, v.flash - delta)
		if v.leaving:
			var k: float = clampf(v.t / LEAVE_TIME, 0.0, 1.0)
			var away := Vector2(-14, 50) if v.dead else Vector2(60, -70)  # ohne Steuerung: abstürzen
			v.pos = v.from + away * k * k
			continue
		if not _is_live(v.ref):
			v.leaving = true
			v.t = 0.0
			v.from = v.pos
			v.dead = mechanic.hangar_down
			if not v.dead:
				v.flash = FLASH_TIME  # letzter Schuss, dann ab
				_last_shot = _muzzle(v.pos)
			continue
		if int(v.ref.shots) < v.shots:
			v.shots = int(v.ref.shots)
			v.flash = FLASH_TIME
			_last_shot = _muzzle(v.pos)
		var hover := _slot_pos(v.slot) + Vector2(0, roundf(sin(_time * 3.0 + v.slot * 2.1) * 1.5))
		var k: float = clampf(v.t / LAUNCH_TIME, 0.0, 1.0)
		k = 1.0 - (1.0 - k) * (1.0 - k)
		v.pos = v.from.lerp(hover, k)
	_visuals = _visuals.filter(func(v: Dictionary) -> bool: return not (v.leaving and v.t > LEAVE_TIME))


func _process(_delta: float) -> void:
	if not _visuals.is_empty() or mechanic != null:
		queue_redraw()


func _draw() -> void:
	var size := TEXTURE.get_size()
	for v in _visuals:
		var p: Vector2 = (v.pos as Vector2).round()
		var alpha: float = 1.0 - clampf(v.t / LEAVE_TIME, 0.0, 1.0) if v.leaving else 1.0
		if v.dead:  # abgeschaltet: kein Triebwerk, dunkel, Funken
			draw_texture(TEXTURE, p - (size / 2.0).floor(), Color(0.45, 0.45, 0.5, alpha))
			if fmod(_time * 9.0 + v.slot, 1.0) < 0.4:
				draw_rect(Rect2(p + Vector2(-1, -size.y / 2.0 - 1), Vector2(2, 2)), Color("#FDE6BF", alpha))
			continue
		# Triebwerksglühen hinten (rechts), flackernd
		var glow := 2.0 + (1.0 if fmod(_time * 12.0 + v.slot, 1.0) < 0.5 else 0.0)
		draw_rect(Rect2(p + Vector2(size.x / 2.0 - 2.0, -1), Vector2(glow, 2)), Color("#FAC775", 0.8 * alpha))
		draw_texture(TEXTURE, p - (size / 2.0).floor(), Color(1, 1, 1, alpha))
		if v.flash > 0.0:
			var m := _muzzle(p)
			draw_rect(Rect2(m - Vector2(2, 1), Vector2(3, 2)), Color("#FDE6BF", alpha))
			draw_rect(Rect2(m - Vector2(1, 2), Vector2(1, 4)), Color("#E24B4A", 0.8 * alpha))


func _muzzle(p: Vector2) -> Vector2:
	return p + Vector2(-TEXTURE.get_width() / 2.0, 0)


## Schwebeplatz am Rand der Schildblase: oben und unten schräg vor dem Bug, der dritte direkt davor.
func _slot_pos(slot: int) -> Vector2:
	var e := view.shield_ellipse()
	var c: Vector2 = e[0]
	var r: Vector2 = e[1]
	var spots := [Vector2(-0.72, -0.72), Vector2(-0.72, 0.72), Vector2(-1.0, 0.0)]
	return c + spots[slot % MAX_SLOTS] * r + Vector2(-4, 0)


func _free_slot() -> int:
	for s in MAX_SLOTS:
		var used := false
		for v in _visuals:
			if v.slot == s and not v.leaving:
				used = true
		if not used:
			return s
	return _visuals.size() % MAX_SLOTS


func _is_live(d: Dictionary) -> bool:
	for x: Dictionary in mechanic.drones:
		if is_same(x, d):
			return true
	return false


func _visual_of(d: Dictionary) -> Dictionary:
	for v in _visuals:
		if is_same(v.ref, d):
			return v
	return {}
