class_name FrontYardPlanner
extends RefCounted
## Vorgärten (P4): vor Gebäuden mit Rücksprung ([member GlbPlacement.setback])
## stehen ein bis drei Pflanzen aus den Paketen buesche, blumen und gras,
## mittig im Streifen zwischen Fassade und Gehweg. Rein: nur Daten.

## Kleinster Rücksprung, ab dem ein Vorgarten entsteht (m).
const MIN_SETBACK := 1.6
## Abstand der Pflanzen entlang der Fassade (m).
const SPACING := 4.0
const MODELS: Array = [
	"buesche/hortensie",
	"buesche/kugelbusch",
	"buesche/flieder",
	"buesche/buchs_kugel",
	"blumen/beet_rund",
	"blumen/rosen",
	"blumen/margeriten",
	"blumen/pflanzkuebel",
	"gras/grasbuechel_wild",
	"gras/ziergras",
]


## [rects]: "gruppe/modell" -> Grundriss (Godot-lokal xz) der verfügbaren Pflanzen.
static func plan(
	buildings: Array[GlbPlacement], rects: Dictionary, seed: int
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var keys: Array = MODELS.filter(func(k: String) -> bool: return rects.has(k))
	if keys.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for b: GlbPlacement in buildings:
		if b.setback < MIN_SETBACK or b.footprint.size() < 4:
			continue
		var forward := -Vector2(b.transform.basis.z.x, b.transform.basis.z.z).normalized()
		var right := Vector2(-forward.y, forward.x)
		var front := _front(b.footprint, forward)
		var width: float = front[1]
		var count := clampi(int(width / SPACING), 1, 3)
		for i: int in count:
			var key: String = keys[rng.randi() % keys.size()]
			var r: Rect2 = rects[key]
			if maxf(r.size.x, r.size.y) > b.setback - 0.4:
				continue
			var off := (float(i) + 0.5) / float(count) - 0.5
			var c: Vector2 = front[0] + forward * (b.setback * 0.5) + right * (off * width * 0.8)
			out.append(_place(key, r, c, right, forward, b))
	return out


## Mitte und Breite der Fassade, die zur Straße zeigt.
static func _front(foot: PackedVector2Array, forward: Vector2) -> Array:
	var pts := Array(foot)
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(forward) > b.dot(forward))
	var a: Vector2 = pts[0]
	var b: Vector2 = pts[1]
	return [(a + b) * 0.5, a.distance_to(b)]


static func _place(
	key: String, r: Rect2, center: Vector2, right: Vector2, forward: Vector2, host: GlbPlacement
) -> GlbPlacement:
	var origin := center - right * r.get_center().x + forward * r.get_center().y
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = GlbPlacement.frame(origin, right, forward, host.transform.origin.y)
	p.footprint = GlbPlacement.polygon_to_world(
		p.transform, BlockBuildingPlanner.rect_to_blender(r)
	)
	p.area_name = host.area_name
	return p
