class_name GreeneryGenerator
extends RefCounted
## Generates greenery objects from areas (pure logic).

## Rocks of the growth brush sit this deep in the ground (model extra `versenken_m`), in m.
const ROCK := "gras/fels_"
const ROCK_SINK := 0.2
const PRESETS: Dictionary = {
	"park":
	{
		"density": 2.0,
		"min_dist": 4.0,
		"mix":
		{
			"baeume/plattenbaum_gruen": 1.0,
			"baeume/blockkrone_gruen": 1.0,
			"baeume/dachbaum_gruen": 1.0,
			"baeume/kippbaum_gruen": 1.0,
			"baeume/schwungbaum_rosa": 0.5,
			"baeume/wuerfelbaum_gelb": 0.5,
			"baeume/plattenbaum_neon_laub": 0.5,
			"pflanzen/busch_rund": 1.0,
			"pflanzen/busch_blueten": 1.0,
			"gras/gras_bueschel_gruen": 1.0
		},
		"ground": "wiese",
		"shape": "polygon"
	},
	"wald":
	{
		"density": 4.0,
		"min_dist": 3.0,
		"mix":
		{
			"baeume/stufenbaum_breit_gruen": 1.0,
			"baeume/stufenbaum_breit_luft_gruen": 1.0,
			"baeume/stufenbaum_mittel_gruen": 1.0,
			"baeume/dachbaum_gruen": 0.5,
			"baeume/blockbirke_gruen": 0.5
		},
		"ground": "gras",
		"shape": "polygon"
	},
	"wiese":
	{
		"density": 1.0,
		"min_dist": 2.0,
		"mix":
		{
			"gras/gras_bueschel_gruen": 1.0,
			"gras/gras_cluster_gruen": 1.0,
			"pflanzen/wildgras_hoch": 1.0,
			"gras/klee_s0": 1.0,
			"pflanzen/wildblumen": 1.0,
			"blumen/tulpen_s0": 1.0,
			"pflanzen/lavendel": 1.0
		},
		"ground": "gras",
		"shape": "polygon"
	},
	"allee":
	{
		"density": 0.0,
		"min_dist": 10.0,
		"mix":
		{
			"baeume/turmbaum_neon_laub": 1.0,
			"baeume/kapselbirke_neon_laub": 1.0,
			"baeume/stufenbaum_mittel_luft_neon_laub": 1.0
		},
		"ground": "keiner",
		"shape": "line"
	},
	"hecke":
	{
		"density": 0.0,
		"min_dist": 2.0,
		"mix": {"pflanzen/hecke_gerade": 1.0},
		"ground": "keiner",
		"shape": "line"
	}
}


static func default_area(preset: String) -> Dictionary:
	var area := {
		"shape": "polygon",
		"points": [],
		"preset": preset,
		"density": 1.0,
		"min_dist": 4.0,
		"mix": {},
		"ground": "gras",
		"seed": 1,
		"scale_jitter": 0.15
	}
	if PRESETS.has(preset):
		var p: Dictionary = PRESETS[preset]
		area["shape"] = p["shape"]
		area["density"] = p["density"]
		area["min_dist"] = p["min_dist"]
		var m := {}
		for k: Variant in p["mix"].keys():
			m[k] = p["mix"][k]
		area["mix"] = m
		area["ground"] = p["ground"]
	return area


static func generate(area: Dictionary, mask: GreeneryMask, margin: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(area.get("seed", 1))
	var poly := GreeneryData.points_of(area)
	var shape := str(area.get("shape", "polygon"))
	var min_dist := float(area.get("min_dist", 4.0))
	var candidates: PackedVector2Array
	if shape == "line":
		candidates = PoissonDisk.along_line(poly, min_dist, float(area.get("side_offset", 0.0)))
	else:
		var max_count := int(area_m2(poly) / 100.0 * float(area.get("density", 1.0)))
		if max_count < 0:
			max_count = 0
		candidates = PoissonDisk.sample(poly, min_dist, PoissonDisk.HARD_CAP, rng)
		candidates = PoissonDisk.pick(_free_only(candidates, mask, margin), max_count, rng)
	var mix: Variant = area.get("mix", {})
	var keys := _sorted_keys(mix)
	var weights := _weights(mix, keys)
	var total_w := 0.0
	for w in weights:
		total_w += w
	var jitter := float(area.get("scale_jitter", 0.15))
	for p in candidates:
		if mask != null and not mask.is_free(p, margin):
			continue
		if keys.is_empty() or total_w <= 0.0:
			continue
		var chosen := _pick_key(keys, weights, total_w, rng)
		var obj := {
			"key": chosen,
			"x": p.x,
			"z": p.y,
			"rot": rng.randf_range(0.0, 360.0),
			"scale": 1.0 + rng.randf_range(-jitter, jitter),
		}
		result.append(obj)
	return result


static func _free_only(
	points: PackedVector2Array, mask: GreeneryMask, margin: float
) -> PackedVector2Array:
	if mask == null:
		return points
	var out := PackedVector2Array()
	for p: Vector2 in points:
		if mask.is_free(p, margin):
			out.append(p)
	return out


static func _sorted_keys(mix: Variant) -> Array:
	var m: Dictionary = mix if mix is Dictionary else {}
	var keys: Array = m.keys()
	keys.sort()
	return keys


static func _weights(mix: Variant, keys: Array) -> Array[float]:
	var m: Dictionary = mix if mix is Dictionary else {}
	var out: Array[float] = []
	for k: Variant in keys:
		out.append(float(m[k]))
	return out


static func _pick_key(
	keys: Array, weights: Array[float], total_w: float, rng: RandomNumberGenerator
) -> String:
	var r := rng.randf() * total_w
	var acc := 0.0
	for i in keys.size():
		acc += weights[i]
		if r <= acc:
			return str(keys[i])
	return str(keys[keys.size() - 1])


static func area_m2(poly: PackedVector2Array) -> float:
	if poly.size() < 3:
		return 0.0
	var o := poly[0]
	var sum := 0.0
	for i in poly.size():
		sum += (poly[i] - o).cross(poly[(i + 1) % poly.size()] - o)
	return absf(sum) * 0.5


static func to_transform(obj: Dictionary) -> Transform3D:
	var x := float(obj.get("x", 0.0))
	var z := float(obj.get("z", 0.0))
	var rot := float(obj.get("rot", 0.0))
	var sc := float(obj.get("scale", 1.0))
	var basis := Basis()
	basis = basis.rotated(Vector3.UP, deg_to_rad(rot))
	basis = basis.scaled(Vector3(sc, sc, sc))
	var y := -ROCK_SINK * sc if str(obj.get("key", "")).begins_with(ROCK) else 0.0
	return Transform3D(basis, Vector3(x, y + float(obj.get("y", 0.0)), z))
