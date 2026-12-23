class_name IslandPlanner
extends RefCounted
## Places the Broadway island buildings on the island blocks ([BlockIslands]).
## Model frame (the package README): Broadway edge = model x = 0, runs toward
## Blender +Y, building on +X. Along the island's Broadway edge (both directions,
## so mirrored too) it searches the placement where the
## footprint lies fully inside the island polygon and the origin is closest to the
## pointed corner. If the assigned model doesn't fit, the next smaller one is tried.
## Pure: footprints come as data, no nodes.

const GROUP := "broadway"
## Broadway direction x = −z/2 + 11 as a unit vector (x, z).
const BROADWAY_DIR := Vector2(-0.4472136, 0.8944272)
## An edge counts as a Broadway edge up to this |sin| to the Broadway direction
## (4°: three islands lie 2.6–3.5° off the Broadway direction).
const PARALLEL_SIN := 0.07
const MIN_EDGE := 4.0
## Search step and lead beyond the edge ends (m).
const STEP := 0.5
const LEAD := 20.0
## Mirrored placements (scale.x = −1) would show the lettering mirrored,
## so they are off; instead every model has a real mirror variant [MIRROR_SUFFIX]
## (Broadway runs toward Blender −y there).
const ALLOW_MIRROR := false
const MIRROR_SUFFIX := "_l"
## Allowed area outside the island (rounding leftovers, m²).
const TOL_AREA := 0.5
## Fallback order, large to small; for every entry the
## mirror variant (+ [MIRROR_SUFFIX]) is tried as well.
const CHAIN: PackedStringArray = [
	"insel_keil_l",
	"insel_trapez_l",
	"insel_trapez_ms",
	"insel_trapez_m",
	"insel_trapez_s",
	"insel_keil_m",
	"insel_keil_s",
	"insel_flach",
	"insel_flach_s",
]
## Top attachments round-robin for buildings with `spitze_anschluss_json`.
const ADDONS: PackedStringArray = [
	"insel_spitze_a",
	"insel_spitze_b",
	"insel_spitze_c",
	"insel_spitze_d",
	"insel_spitze_e",
	"insel_spitze_f"
]


## [footprints]: model -> footprint (Blender xy); [anchors]: model ->
## attachment position (Godot local); [avoid]: areas without buildings (squares).
static func plan(
	blocks: Array[BlockFinder.Block],
	footprints: Dictionary,
	anchors: Dictionary,
	avoid: Array[PackedVector2Array],
	cover: StreetCover = null
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for b: BlockFinder.Block in blocks:
		if b.island.is_empty():
			continue
		var p := place_block(b, footprints, avoid, cover)
		if p == null:
			continue
		if anchors.has(p.model):
			p.addon = ADDONS[out.size() % ADDONS.size()]
			if is_mirrored(p.model):
				p.addon += MIRROR_SUFFIX
			p.addon_offset = anchors[p.model]
		out.append(p)
	return out


## Best fitting model for an island block; null if none fits.
static func place_block(
	b: BlockFinder.Block,
	footprints: Dictionary,
	avoid: Array[PackedVector2Array],
	cover: StreetCover = null
) -> GlbPlacement:
	var start := CHAIN.find(b.island)
	for i: int in range(maxi(start, 0), CHAIN.size()):
		for model: String in [CHAIN[i], CHAIN[i] + MIRROR_SUFFIX]:
			if not footprints.has(model) or (footprints[model] as PackedVector2Array).is_empty():
				continue
			var p := fit(b, model, footprints[model], avoid, cover)
			if p != null:
				return p
	return null


## All model names (original and mirror variant) for the catalog.
static func all_models() -> PackedStringArray:
	var out := PackedStringArray()
	for m: String in CHAIN:
		out.append(m)
		out.append(m + MIRROR_SUFFIX)
	return out


## true for mirror variants; `insel_keil_l` is the original (size L).
static func is_mirrored(model: String) -> bool:
	return model.ends_with(MIRROR_SUFFIX) and not CHAIN.has(model)


## Placement of [model] with footprint [foot] in block [b]; null if it doesn't fit.
static func fit(
	b: BlockFinder.Block,
	model: String,
	foot: PackedVector2Array,
	avoid: Array[PackedVector2Array],
	cover: StreetCover = null
) -> GlbPlacement:
	var best: GlbPlacement = null
	var best_d := INF
	for frame: Array in edge_frames(b.polygon):
		var start: Vector2 = frame[0]
		var e: Vector2 = frame[1]
		var length: float = frame[3]
		var t := -LEAD
		while t <= length + LEAD:
			var xf := GlbPlacement.frame(start + e * t, frame[2], e, b.base_height)
			var world := GlbPlacement.polygon_to_world(xf, foot)
			var ok := GlbPlacement.outside_area(world, b.polygon) < TOL_AREA
			if ok and cover != null:
				ok = not cover.blocks(world, b.base_height)
			if ok and not GlbPlacement.overlaps(world, avoid):
				var d := (start + e * t).distance_to(b.tip)
				if d < best_d:
					best_d = d
					best = _make(model, xf, world, b.area_name)
				break
			t += STEP
	return best


## Two frames [start, e, n, length] per Broadway edge: e along the edge
## (both directions), n points into the island.
static func edge_frames(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for i: int in poly.size():
		var a := poly[i]
		var c := poly[(i + 1) % poly.size()]
		var d := c - a
		if d.length() < MIN_EDGE or absf(d.normalized().cross(BROADWAY_DIR)) > PARALLEL_SIN:
			continue
		for pair: Array in [[a, c], [c, a]]:
			var s: Vector2 = pair[0]
			var e: Vector2 = (pair[1] - s).normalized()
			var n := Vector2(-e.y, e.x)
			if not Geometry2D.is_point_in_polygon((a + c) * 0.5 + n * 0.5, poly):
				n = -n
			if ALLOW_MIRROR or GlbPlacement.frame(s, n, e, 0.0).basis.determinant() > 0.0:
				out.append([s, e, n, d.length()])
	return out


static func _make(
	model: String, xf: Transform3D, world: PackedVector2Array, area_name: String
) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = GROUP
	p.model = model
	p.transform = xf
	p.footprint = world
	p.area_name = area_name
	return p
