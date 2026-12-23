class_name ParkPlanner
extends RefCounted
## Parks: fills park areas by fixed rules instead of with scattered
## single pieces. Along the paths lamps (alternating sides) and benches with
## trash cans, flower beds in some spots; away from the paths amenities
## (pavilion, picnic, playground, drinking fountain); then trees on a
## jittered grid, bushes at the edge and grass tufts. Everything as
## [GlbPlacement] (MultiMesh with far stage via [CityBuildings]). Pure.

const LAMP := "props/parklaterne_neon"
const BENCH := "props/parkbank_klassisch_neon"
const BIN := "props/muelleimer_stadt_neon"
const BEDS: Array = [
	"blumen/beet_rund_s0",
	"blumen/beet_lang_s0",
	"blumen/rosen_s0",
	"blumen/tulpen_s0",
	"pflanzen/lavendel",
	"pflanzen/wildblumen",
]
const FEATURES: Array = [
	"props/pavillon_neon",
	"props/picknicktisch_neon",
	"props/picknicktisch_neon",
	"props/trinkbrunnen_neon",
	"props/tischtennisplatte_neon",
	"park/schaukel",
	"park/rutsche",
	"props/sandkasten_neon",
	"park/wippe",
	"props/picknicktisch_neon",
	"props/trinkbrunnen_neon",
	"props/springbrunnen_neon",
	"props/infotafel_park_neon",
	"props/wegweiser_park_neon",
	"props/felsengruppe",
	"props/moosfelsen_neon",
	"props/stamm_umgefallen",
	"props/baumstumpf_moos_neon",
	"props/pilzgruppe_neon",
]
## Tree species with weight (`neonpixel-blockbaeume`); about every fourth tree carries neon.
const TREES: Dictionary = {
	"baeume/plattenbaum_gruen": 3.0,
	"baeume/blockkrone_gruen": 2.5,
	"baeume/dachbaum_gruen": 2.0,
	"baeume/kippbaum_gruen": 1.5,
	"baeume/blockbirke_gruen": 1.5,
	"baeume/schwungbaum_gruen": 1.5,
	"baeume/stufenbaum_breit_gruen": 1.5,
	"baeume/stufenbaum_breit_luft_gruen": 1.0,
	"baeume/schwungbaum_rosa": 1.0,
	"baeume/wuerfelbaum_gelb": 0.8,
	"baeume/kippbaum_orange": 0.7,
	"baeume/plattenbaum_dunkelrot": 0.5,
	"baeume/plattenbaum_neon_laub": 1.0,
	"baeume/schwungbaum_neon_laub": 1.0,
	"baeume/dachbaum_neon_laub": 1.0,
	"baeume/blockkrone_neon_laub": 1.0,
	"baeume/dachbaum_neon_holz": 1.0,
	"baeume/wuerfelbaum_neon_laub": 0.8,
}
const BUSHES: Array = [
	"pflanzen/busch_rund",
	"pflanzen/busch_beeren",
	"pflanzen/busch_blueten",
	"pflanzen/busch_moos",
	"pflanzen/strauch_wild",
	"pflanzen/busch_rund_neon",
]
const GRASS: Array = [
	"gras/gras_bueschel_gruen",
	"gras/gras_cluster_gruen",
	"pflanzen/grasbueschel",
	"pflanzen/wildgras_hoch",
	"pflanzen/farn",
]
## Spacings (m): lamps along the paths, a bench every two lamps,
## side offset from the path center, trees, bushes at the edge, free strip at the path.
const LAMP_STEP := 24.0
const SIDE := 2.8
const TREE_STEP := 13.0
const BUSH_STEP := 9.0
const PATH_CLEAR := 4.5
## Grass tufts per m² of park area.
const GRASS_DENSITY := 1.0 / 160.0


## Working state of one run.
class Ctx:
	extends RefCounted
	var parks: Array[PackedVector2Array] = []
	var paths: Array[PackedVector2Array] = []
	var rects: Dictionary = {}
	var taken: Array[PackedVector2Array] = []
	var rng := RandomNumberGenerator.new()
	var out: Array[GlbPlacement] = []


## All models the planner can place.
static func models() -> Array:
	return [LAMP, BENCH, BIN] + BEDS + FEATURES + TREES.keys() + BUSHES + GRASS


## [parks]: park areas (xz); [paths]: path axes; [rects]: footprints of the
## available models; [taken]: areas already occupied.
static func plan(
	parks: Array[PackedVector2Array],
	paths: Array[PackedVector2Array],
	rects: Dictionary,
	taken: Array[PackedVector2Array],
	seed: int
) -> Array[GlbPlacement]:
	var ctx := Ctx.new()
	ctx.parks = parks
	ctx.paths = paths
	ctx.rects = rects
	ctx.taken = taken.duplicate()
	ctx.rng.seed = seed
	_path_furniture(ctx)
	if not paths.is_empty():
		_features(ctx)
	_trees(ctx)
	_edge_bushes(ctx)
	_grass(ctx)
	return ctx.out


static func _path_furniture(ctx: Ctx) -> void:
	for path: PackedVector2Array in ctx.paths:
		var k := 0
		var s := LAMP_STEP * 0.5
		var length := _length(path)
		while s < length:
			var at := _at(path, s)
			var c: Vector2 = at[0]
			var d: Vector2 = at[1]
			var n := Vector2(-d.y, d.x)
			var side := 1.0 if k % 2 == 0 else -1.0
			_put(ctx, LAMP, c + n * side * SIDE, d, false)
			if k % 2 == 0:
				var bench := c - n * side * SIDE
				if _put(ctx, BENCH, bench, n * side, false):
					_put(ctx, BIN, bench + d * 1.8, n * side, false)
			if k % 3 == 1:
				_put(ctx, _pick(ctx, BEDS), c + n * side * (SIDE + 3.0), d, false)
			k += 1
			s += LAMP_STEP


## Amenities at random spots 8–16 m beside a path.
static func _features(ctx: Ctx) -> void:
	for key: String in FEATURES:
		for attempt: int in 30:
			var path: PackedVector2Array = ctx.paths[ctx.rng.randi() % ctx.paths.size()]
			var at := _at(path, ctx.rng.randf() * _length(path))
			var d: Vector2 = at[1]
			var n := Vector2(-d.y, d.x) * (1.0 if ctx.rng.randf() < 0.5 else -1.0)
			var c: Vector2 = at[0] + n * ctx.rng.randf_range(8.0, 16.0)
			if _put(ctx, key, c, -n, true):
				break


static func _trees(ctx: Ctx) -> void:
	var keys: Array = TREES.keys()
	var weights: Array = TREES.values()
	for park: PackedVector2Array in ctx.parks:
		var box := _bounds(park)
		var z := box.position.y + TREE_STEP * 0.5
		while z < box.end.y:
			var x := box.position.x + TREE_STEP * 0.5
			while x < box.end.x:
				var j := Vector2(ctx.rng.randf_range(-4, 4), ctx.rng.randf_range(-4, 4))
				var key: String = CityQuarters.weighted_order(keys, weights, ctx.rng)[0]
				_put(ctx, key, Vector2(x, z) + j, Vector2.from_angle(ctx.rng.randf() * TAU), true)
				x += TREE_STEP
			z += TREE_STEP


## Bushes 3 m inside the park edge.
static func _edge_bushes(ctx: Ctx) -> void:
	for park: PackedVector2Array in ctx.parks:
		for inset: PackedVector2Array in Geometry2D.offset_polygon(park, -3.0):
			var ring := inset.duplicate()
			ring.append(inset[0])
			var s := 0.0
			while s < _length(ring):
				var at := _at(ring, s)
				_put(ctx, _pick(ctx, BUSHES), at[0], at[1], true)
				s += BUSH_STEP * ctx.rng.randf_range(0.7, 1.4)


static func _grass(ctx: Ctx) -> void:
	for park: PackedVector2Array in ctx.parks:
		var box := _bounds(park)
		var count := int(absf(_area(park)) * GRASS_DENSITY)
		for i: int in count:
			var c := box.position + Vector2(ctx.rng.randf(), ctx.rng.randf()) * box.size
			_put(ctx, _pick(ctx, GRASS), c, Vector2.from_angle(ctx.rng.randf() * TAU), true)


## Places [key] with center [c], front toward [forward]; only fully inside the park,
## free and (with [clear_path]) not on the path. true on success.
static func _put(ctx: Ctx, key: String, c: Vector2, forward: Vector2, clear_path: bool) -> bool:
	if not ctx.rects.has(key):
		return false
	var r: Rect2 = ctx.rects[key]
	var f := forward.normalized()
	var right := Vector2(-f.y, f.x)
	var origin := c - right * r.get_center().x + f * r.get_center().y
	var xf := GlbPlacement.frame(origin, right, f, 0.0)
	var foot := GlbPlacement.polygon_to_world(xf, BlockBuildingPlanner.rect_to_blender(r))
	if not _in_park(ctx, foot):
		return false
	var reach := maxf(r.size.x, r.size.y) * 0.5
	if clear_path and _path_dist(ctx, c) < PATH_CLEAR + reach:
		return false
	if not clear_path and _path_dist(ctx, c) < reach + 1.0:
		return false
	if GlbPlacement.overlaps(foot, ctx.taken):
		return false
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	p.footprint = foot
	p.area_name = "PARK"
	ctx.out.append(p)
	ctx.taken.append(foot)
	return true


static func _in_park(ctx: Ctx, foot: PackedVector2Array) -> bool:
	for park: PackedVector2Array in ctx.parks:
		if GlbPlacement.outside_area(foot, park) < 0.001:
			return true
	return false


static func _path_dist(ctx: Ctx, c: Vector2) -> float:
	var best := INF
	for path: PackedVector2Array in ctx.paths:
		for i: int in path.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(c, path[i], path[i + 1])
			best = minf(best, c.distance_to(q))
	return best


static func _pick(ctx: Ctx, keys: Array) -> String:
	return keys[ctx.rng.randi() % keys.size()]


static func _length(path: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in path.size() - 1:
		s += path[i].distance_to(path[i + 1])
	return s


## Point and direction at arc length [s].
static func _at(path: PackedVector2Array, s: float) -> Array:
	for i: int in path.size() - 1:
		var l := path[i].distance_to(path[i + 1])
		if s <= l or i == path.size() - 2:
			var d := (path[i + 1] - path[i]).normalized()
			return [path[i] + d * minf(s, l), d]
		s -= l
	return [path[0], Vector2.RIGHT]


static func _bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0], Vector2.ZERO)
	for v: Vector2 in poly:
		r = r.expand(v)
	return r


static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i: int in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return s * 0.5


## Rectangle of area [area_name] as a polygon (xz).
static func area_rect(plan: StreetPlanData, area_name: String) -> PackedVector2Array:
	for a: StreetPlanData.Area in plan.areas:
		if a.name == area_name:
			return rect_polygon(a.rect)
	return PackedVector2Array()


static func rect_polygon(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array(
		[r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	)
