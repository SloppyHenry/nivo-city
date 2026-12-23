class_name FrontYardPlanner
extends RefCounted
## Front yards: in front of buildings with a setback ([member GlbPlacement.setback])
## stand one to three plants from the pflanzen, blumen and gras packages,
## centered in the strip between facade and sidewalk. Pure: data only.

## Smallest setback from which a front yard is created (m).
const MIN_SETBACK := 1.6
## Spacing of the plants along the facade (m).
const SPACING := 4.0
const MODELS: Array = [
	"pflanzen/busch_blueten",
	"pflanzen/busch_rund",
	"pflanzen/busch_beeren",
	"pflanzen/formschnitt_kugel",
	"pflanzen/formschnitt_kugel_neon",
	"blumen/beet_rund_s0",
	"blumen/rosen_s0",
	"pflanzen/wildblumen",
	"pflanzen/lavendel",
	"blumen/pflanzkuebel_s0",
	"gras/gras_bueschel_gruen",
	"pflanzen/wildgras_hoch",
]


## [rects]: "group/model" -> footprint (Godot local xz) of the available plants.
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


## Center and width of the facade facing the street.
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
