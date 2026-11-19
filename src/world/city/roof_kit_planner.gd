class_name RoofKitPlanner
extends RefCounted
## Dach- und Fassadenbausatz (B38, Gruppe `dachbausatz`): setzt zufällig
## Wassertanks, Antennen, Werbetafeln … auf flache Dächer und Neonfahnen,
## Klimageräte an Fronten, damit gleiche Gebäude verschieden aussehen.
## Rein: Grundrisse ([rects], Godot-lokal xz, Front = min z) und Dachhöhen
## ([tops]) kommen als Daten.

const GROUP := "dachbausatz"
## Modelle mit flachem Dach (Giebel, Kronen und Spitzen bleiben frei).
const FLAT_ROOFS: PackedStringArray = [
	"hochhaeuser/buero_glas",
	"hochhaeuser/wohnturm",
	"hochhaeuser/hotel_neon",
	"hochhaeuser/podium",
	"stadtbauten/buero_mittel",
	"stadtbauten/kaufhaus",
	"stadtbauten/parkhaus",
	"stadtbauten/supermarkt",
	"stadtbauten/lagerhalle",
	"bahnhofsviertel/hotel_komet",
	"bahnhofsviertel/hotel_luna",
	"bahnhofsviertel/hotel_orbit",
	"bahnhofsviertel/motel",
	"kulturmeile/galerie",
	"kulturmeile/kunstschule",
	"hinterhoefe/hinterhaus",
]
const ROOF: PackedStringArray = [
	"wassertank",
	"antennenwald",
	"lueftungsblock",
	"dachgarten",
	"dachwerbetafel_s",
	"dachwerbetafel_m",
	"dachwerbetafel_l",
]
## Landeplatz nur auf hohen Dächern.
const PAD := "landeplatz"
const PAD_MIN_TOP := 40.0
## Fronten mit Fahnen/Klimageräten (Läden, Hotels, Bars).
const FACADE_HOSTS: PackedStringArray = [
	"hochhaeuser/hotel_neon",
	"bahnhofsviertel/hotel_komet",
	"bahnhofsviertel/hotel_luna",
	"bahnhofsviertel/hotel_orbit",
	"bahnhofsviertel/pfandhaus",
	"stadtbauten/buero_mittel",
	"stadtbauten/gruenderzeit",
	"altstadt/haus_hoch",
	"altstadt/haus_erker",
	"altstadt/haus_buch",
	"haeuser/stadthaus_laden",
]
const FLAGS: PackedStringArray = ["neonfahne_bar", "neonfahne_hotel", "neonfahne_nudeln"]
const ROOF_CHANCE := 0.55
const FACADE_CHANCE := 0.35
const MARGIN := 1.0
## Unterkante der Fahnen über dem Boden (über den Ladenschildern).
const FLAG_Y := 4.5


static func models() -> Array:
	var out: Array = []
	for m: String in ROOF + FLAGS + PackedStringArray([PAD]):
		out.append(GROUP + "/" + m)
	return out


## [rects]/[tops]: "gruppe/modell" -> Rect2 bzw. Dachhöhe (m) für Gebäude und Teile.
static func plan(
	buildings: Array[GlbPlacement], rects: Dictionary, tops: Dictionary, seed: int
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for b: GlbPlacement in buildings:
		var key := b.group + "/" + b.model
		if not rects.has(key):
			continue
		if FLAT_ROOFS.has(key) and rng.randf() < ROOF_CHANCE:
			_roof(b, rects[key], float(tops[key]), rects, rng, out)
		if FACADE_HOSTS.has(key) and rng.randf() < FACADE_CHANCE:
			_flag(b, rects[key], float(tops[key]), rects, tops, rng, out)
	return out


static func _roof(
	b: GlbPlacement,
	r: Rect2,
	top: float,
	rects: Dictionary,
	rng: RandomNumberGenerator,
	out: Array[GlbPlacement]
) -> void:
	var used: Array[Rect2] = []
	var pad := top >= PAD_MIN_TOP and rng.randf() < 0.3
	for n: int in 1 + rng.randi() % 2:
		var m: String = PAD if pad and n == 0 else ROOF[rng.randi() % ROOF.size()]
		var key := GROUP + "/" + m
		if not rects.has(key):
			continue
		var part: Rect2 = rects[key]
		var free := r.grow(-MARGIN)
		if part.size.x > free.size.x or part.size.y > free.size.y:
			continue
		var x := rng.randf_range(free.position.x - part.position.x, free.end.x - part.end.x)
		var z := rng.randf_range(free.position.y - part.position.y, free.end.y - part.end.y)
		var spot := Rect2(part.position + Vector2(x, z), part.size)
		if used.any(func(u: Rect2) -> bool: return u.intersects(spot)):
			continue
		used.append(spot)
		out.append(_part(b, m, Vector3(x, top, z)))


static func _flag(
	b: GlbPlacement,
	r: Rect2,
	top: float,
	rects: Dictionary,
	tops: Dictionary,
	rng: RandomNumberGenerator,
	out: Array[GlbPlacement]
) -> void:
	var m: String = FLAGS[rng.randi() % FLAGS.size()]
	var key := GROUP + "/" + m
	if not rects.has(key) or not tops.has(key):
		return
	var part: Rect2 = rects[key]
	if FLAG_Y + float(tops[key]) > top or r.size.x < part.size.x + 2.0 * MARGIN:
		return
	var left := rng.randf() < 0.5
	var x := r.position.x + MARGIN - part.position.x if left else r.end.x - MARGIN - part.end.x
	# Rückseite der Fahne an die Front (min z) des Gebäudes.
	out.append(_part(b, m, Vector3(x, FLAG_Y, r.position.y - part.end.y)))


static func _part(b: GlbPlacement, model: String, local: Vector3) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = GROUP
	p.model = model
	p.transform = b.transform * Transform3D(Basis.IDENTITY, local)
	p.area_name = b.area_name
	return p
