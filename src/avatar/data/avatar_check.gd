class_name AvatarCheck
extends RefCounted
## Prüft ein Avatar-Profil ([method AvatarConfig.to_dict]), wie Server und Spielstand es
## annehmen: bekannte Teile, Farbindizes im Bereich, begrenzte Größe. Gültig ist außerdem
## die Kurzform `{"seed": n}` (Figur aus dem Generator). Reine Logik, lädt keine Modelle.

## Größtes Profil als JSON-Text.
const MAX_LENGTH := 4096
const MAX_SEED := 4294967295
const KEYS: Array[String] = [
	"version", "teile", "accessoires", "farben", "ausdruck", "groesse", "seed"
]
const MIN_HEIGHT := 0.85
const MAX_HEIGHT := 1.15

static var _catalog: AvatarCatalog


## "" wenn [param raw] annehmbar ist, sonst der Grund.
static func problem(raw: Variant) -> String:
	if not raw is Dictionary:
		return "Kein Profil"
	var d: Dictionary = raw
	if d.size() > KEYS.size() or JSON.stringify(d).length() > MAX_LENGTH:
		return "Profil zu groß"
	if d.keys() == ["seed"]:
		return "" if _is_whole(d["seed"], 0, MAX_SEED) else "Ungültiger Startwert"
	for key: String in KEYS:
		if not d.has(key):
			return "Angabe fehlt: %s" % key
	if d.size() != KEYS.size():
		return "Unbekannte Angabe"
	if not _is_whole(d["version"], AvatarConfig.VERSION, AvatarConfig.VERSION):
		return "Unbekannte Version"
	var parts := _parts_problem(d["teile"])
	if not parts.is_empty():
		return parts
	var colors := _colors_problem(d["farben"])
	if not colors.is_empty():
		return colors
	return _rest_problem(d)


## Geprüftes Profil mit festen Typen (ganze Zahlen als `int`); {} wenn unbrauchbar.
static func clean(raw: Variant) -> Dictionary:
	if not problem(raw).is_empty():
		return {}
	var d: Dictionary = raw
	if d.size() == 1:
		return {"seed": int(d["seed"])}
	return AvatarConfig.from_dict(d).to_dict()


static func catalog() -> AvatarCatalog:
	if _catalog == null:
		_catalog = AvatarCatalog.new()
	return _catalog


static func _parts_problem(raw: Variant) -> String:
	var expected: Dictionary = AvatarConfig.new().parts
	if not raw is Dictionary or (raw as Dictionary).size() != expected.size():
		return "Teile unvollständig"
	for slot: String in expected:
		var id: Variant = (raw as Dictionary).get(slot)
		if not id is String or not catalog().options(slot).has(id):
			return "Unbekanntes Teil: %s" % slot
	return ""


static func _colors_problem(raw: Variant) -> String:
	if not raw is Dictionary:
		return "Farben fehlen"
	var d: Dictionary = raw
	for role: Variant in d:
		if not role is String or not AvatarColors.LISTS.has(role):
			return "Unbekannte Farbrolle"
		if not _is_whole(d[role], 0, AvatarColors.color_count(role) - 1):
			return "Farbe außerhalb der Liste: %s" % role
	return ""


## Zubehör, Ausdruck, Größe und Startwert.
static func _rest_problem(d: Dictionary) -> String:
	var worn: Variant = d["accessoires"]
	if not worn is Array:
		return "Zubehör fehlt"
	var seen := {}
	for id: Variant in worn:
		if not id is String or not catalog().options("accessoires").has(id) or seen.has(id):
			return "Unbekanntes Zubehör"
		seen[id] = true
	if not d["ausdruck"] is String or not AvatarCatalog.EXPRESSIONS.has(d["ausdruck"]):
		return "Unbekannter Ausdruck"
	var height: Variant = d["groesse"]
	if not (height is float or height is int):
		return "Größe fehlt"
	if not (float(height) >= MIN_HEIGHT - 0.001 and float(height) <= MAX_HEIGHT + 0.001):
		return "Größe außerhalb des Bereichs"
	return "" if _is_whole(d["seed"], -1, MAX_SEED) else "Ungültiger Startwert"


static func _is_whole(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)):
		return false
	return floorf(float(value)) == float(value) and value >= low and value <= high
