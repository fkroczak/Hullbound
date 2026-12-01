class_name CrewArt
extends RefCounted
## Grafiken der Crew je Spezies: Figur an Bord (Sheet mit 4 Richtungen und Posen, je 16 × 16) und
## Porträt (40 × 44, Blick nach unten) aus assets/crew/. Angezeigt wird überall die Bord-Figur
## (`draw_board_figure`), damit die Crew einheitlich pixelig ist; die Porträts bleiben als Vorlage. Je Person gibt es Varianten nach Geschlecht und
## Farbe (<spezies>_<w|m><0-2>_..., tools/artgen/crew_variants.py). Fehlt eine Datei, gilt die
## Grundform der Spezies, dann der Mensch.
## Porträts zeigen immer die ganze Figur: `draw_figure` schneidet auf die genutzte Fläche des Bildes
## (ohne durchsichtigen Rand) zu und passt sie mit einem Faktor für beide Achsen zentriert ein.

const SHEET := "res://assets/crew/%s_klein_sheet.png"
const PORTRAIT := "res://assets/crew/%s_gross_unten.png"

static var _cache: Dictionary = {}
static var _used: Dictionary = {}


static func sheet(species: String) -> Texture2D:
	return _texture(SHEET, species)


static func portrait(species: String) -> Texture2D:
	return _texture(PORTRAIT, species)


## Figur und Porträt einer bestimmten Person (Geschlecht und Farbvariante).
static func sheet_of(species: String, gender: String, look: int) -> Texture2D:
	return _variant(SHEET, species, gender, look)


static func portrait_of(species: String, gender: String, look: int) -> Texture2D:
	return _variant(PORTRAIT, species, gender, look)


static func _variant(pattern: String, species: String, gender: String, look: int) -> Texture2D:
	var key := pattern % ("%s_%s%d" % [species, gender, look])
	if not _cache.has(key):
		_cache[key] = load(key) if ResourceLoader.exists(key) else _texture(pattern, species)
	return _cache[key]


static func _texture(pattern: String, species: String) -> Texture2D:
	var key := pattern % species
	if not _cache.has(key):
		_cache[key] = load(key) if ResourceLoader.exists(key) else load(pattern % Species.DEFAULT)
	return _cache[key]


## Genutzte Fläche eines Porträts (ohne durchsichtigen Rand), je Textur zwischengespeichert.
static func figure_rect(tex: Texture2D) -> Rect2:
	if not _used.has(tex):
		var img := tex.get_image()
		var used := img.get_used_rect() if img else Rect2i()
		_used[tex] = Rect2(used) if used.has_area() else Rect2(Vector2.ZERO, tex.get_size())
	return _used[tex]


## Maßstab, mit dem die ganze Figur in `box` passt: höchstens `max_scale` (0,5 = halbe Größe,
## bei 4-facher Fensterskalierung genau 2 Bildschirmpixel je Bildpixel), sonst kleiner.
static func figure_scale(tex: Texture2D, box: Vector2, max_scale := 0.5) -> float:
	var src := figure_rect(tex).size
	return minf(max_scale, minf(box.x / src.x, box.y / src.y))


## Zeichnet die ganze Figur zentriert in `box` (Crew-Liste, Händler).
static func draw_figure(canvas: CanvasItem, tex: Texture2D, box: Rect2, max_scale := 0.5) -> void:
	var src := figure_rect(tex)
	var dest_size := src.size * figure_scale(tex, box.size, max_scale)
	var pos := (box.position + (box.size - dest_size) / 2.0).round()
	canvas.draw_texture_rect_region(tex, Rect2(pos, dest_size), src)


## Zeilen im Sheet (tools/artgen/crew_poses.py): Stand, Gehen ×2, Arbeiten ×2, Kämpfen ×2.
const POSE_STAND := 0
const POSE_WALK := 1
const POSE_WORK := 3
const POSE_FIGHT := 5
## Tätigkeiten mit den Händen am Gerät (Reparieren, Löschen, Flicken, Aufbrechen …).
const WORK_ACTIVITIES := ["reparieren", "flicken", "loeschen", "aufbrechen", "sabotieren"]
## Spalten im Sheet: unten, oben, links, rechts.
const COLUMN_BY_FACING := {Vector2i.DOWN: 0, Vector2i.UP: 1, Vector2i.LEFT: 2, Vector2i.RIGHT: 3}


## Sprite für eine Bord-Figur einrichten (Sheet mit 4 Richtungen und so vielen Posen, wie es hat).
static func setup_sprite(sprite: Sprite2D, tex: Texture2D) -> void:
	sprite.texture = tex
	sprite.hframes = 4
	sprite.vframes = maxi(int(tex.get_height()) / 16, 1) if tex else 1


## Bild einer Figur: Richtung und Pose. Gehen wechselt je halbe Kachel, Arbeiten und Kämpfen im Takt.
static func frame_of(sprite: Sprite2D, member: CrewMember, time: float) -> int:
	var column: int = COLUMN_BY_FACING.get(member.facing, 0)
	var pose := POSE_STAND
	if member.is_moving():
		var steps := float(member.tile.x + member.tile.y) + member.step_progress
		pose = POSE_WALK + int(floor(steps * 2.0)) % 2
	elif member.activity == "kaempfen":
		pose = POSE_FIGHT + (1 if fmod(time * 5.0, 1.0) < 0.5 else 0)
	elif WORK_ACTIVITIES.has(member.activity):
		pose = POSE_WORK + (1 if fmod(time * 6.0, 1.0) < 0.5 else 0)
	if pose + 1 > sprite.vframes:
		pose = POSE_STAND
	return pose * 4 + column


## Bord-Figur (Blick nach unten, Standbild aus dem Sheet) mittig in `box`, in Originalgröße oder
## ganzzahlig vergrößert (`zoom`), also nie feiner als an Bord. Überall, wo Crew gezeigt wird
## (Crew-Liste, Händler, Startauswahl), statt der großen Porträts.
static func draw_board_figure(canvas: CanvasItem, member: CrewMember, box: Rect2, modulate := Color.WHITE, zoom := 1) -> void:
	draw_sheet_figure(canvas, sheet_of(member.species, member.gender, member.look), box, modulate, zoom)


static func draw_sheet_figure(canvas: CanvasItem, tex: Texture2D, box: Rect2, modulate := Color.WHITE, zoom := 1) -> void:
	var key := [tex, "board"]
	if not _used.has(key):
		var img := tex.get_image()
		var used := img.get_region(Rect2i(0, 0, 16, 16)).get_used_rect() if img else Rect2i()
		_used[key] = Rect2(used) if used.has_area() else Rect2(0, 0, 16, 16)
	var src: Rect2 = _used[key]
	var dest := src.size * zoom
	var pos := (box.position + (box.size - dest) / 2.0).round()
	canvas.draw_texture_rect_region(tex, Rect2(pos, dest), src, modulate)
