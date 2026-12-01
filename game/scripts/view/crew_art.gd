class_name CrewArt
extends RefCounted
## Grafiken der Crew je Spezies: Figur an Bord (Sheet mit 4 Richtungen, je 16 × 16) und Porträt
## (40 × 44, Blick nach unten) aus assets/crew/. Je Person gibt es Varianten nach Geschlecht und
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
