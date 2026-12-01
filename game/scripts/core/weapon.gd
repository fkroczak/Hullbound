class_name Weapon
extends RefCounted
## Eine Waffe an Bord. Werte kommen aus data/weapons.json.
## Mit Energie lädt sie auf; ohne Energie entlädt sie sich schnell.

const DEFS_PATH := "res://data/weapons.json"
const DRAIN_FACTOR := 3.0

static var _defs: Dictionary = {}

var id: String
var display_name: String
var cost := 1
var charge_time := 10.0
var shots := 1
var damage := 1
## Chancen bei einem Treffer: System im Raum beschädigt, Feuer, Hüllenbruch.
var system_chance := 0.5
var fire_chance := 0.2
var breach_chance := 0.1
## Schildschichten, die der Schuss durchschlägt, ohne sie zu verbrauchen (9 = alle).
var pierce := 0
var charge := 0.0
## Vom Spieler eingeschaltet; ob sie wirklich Energie hat, steht in `powered`.
var wanted := false
var powered := false
## Zielraum im gegnerischen Schiff, -1 = kein Ziel (feuert nicht).
var target := -1


## Gibt es diese Waffe (z. B. für Spielstände aus älteren Versionen)?
static func known(weapon_id: String) -> bool:
	_load_defs()
	return _defs.has(weapon_id) and not weapon_id.begins_with("_")


## Alle Waffen aus data/weapons.json (ohne Einträge wie _doc).
static func all_ids() -> Array[String]:
	_load_defs()
	var out: Array[String] = []
	for id: String in _defs:
		if not id.begins_with("_"):
			out.append(id)
	return out


## Kaufpreis beim Händler in Rohstoffen.
static func price_of(weapon_id: String) -> int:
	_load_defs()
	return int((_defs.get(weapon_id, {}) as Dictionary).get("price", 30))


static func text_of(weapon_id: String) -> String:
	_load_defs()
	return Loc.t(str((_defs.get(weapon_id, {}) as Dictionary).get("text", "")))


static func name_of(weapon_id: String) -> String:
	_load_defs()
	return Loc.t(str((_defs.get(weapon_id, {}) as Dictionary).get("name", weapon_id)))


## Kurzwerte für Händler und Schiffsbildschirm, z. B. „2×1 · 1 Energie · 8 s“.
static func summary(weapon_id: String) -> String:
	_load_defs()
	var d: Dictionary = _defs.get(weapon_id, {})
	var text: String = Loc.t("%d×%d · %d Energie · %d s") % [int(d.get("shots", 1)), int(d.get("damage", 1)), int(d.get("power", 1)), roundi(float(d.get("charge", 10.0)))]
	var pierce := int(d.get("pierce", 0))
	if pierce >= 9:
		text += " · " + Loc.t("ignoriert Schilde")
	elif pierce > 0:
		text += " · " + Loc.t("durchschlägt %d Schild") % pierce
	return text


static func _load_defs() -> void:
	if _defs.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFS_PATH))
		_defs = data if typeof(data) == TYPE_DICTIONARY else {}


static func create(weapon_id: String) -> Weapon:
	_load_defs()
	assert(_defs.has(weapon_id), "Unbekannte Waffe: %s" % weapon_id)
	var d: Dictionary = _defs.get(weapon_id, {})
	var w := Weapon.new()
	w.id = weapon_id
	w.display_name = d.get("name", weapon_id)
	w.cost = int(d.get("power", 1))
	w.charge_time = float(d.get("charge", 10.0))
	w.shots = int(d.get("shots", 1))
	w.damage = int(d.get("damage", 1))
	w.system_chance = float(d.get("system", w.system_chance))
	w.fire_chance = float(d.get("fire", w.fire_chance))
	w.breach_chance = float(d.get("breach", w.breach_chance))
	w.pierce = int(d.get("pierce", 0))
	return w


func is_ready() -> bool:
	return powered and charge >= charge_time


func ratio() -> float:
	return clampf(charge / charge_time, 0.0, 1.0)


## Sekunden bis zum Schuss bei diesem Ladetempo.
func seconds_left(speed: float) -> float:
	return maxf(charge_time - charge, 0.0) / maxf(speed, 0.01)


func update(delta: float, speed: float) -> void:
	if powered:
		charge = minf(charge + delta * speed, charge_time)
	else:
		charge = maxf(charge - delta * DRAIN_FACTOR, 0.0)
