class_name BlockBuildingPlanner
extends RefCounted
## Places GLB city buildings on the normal blocks (not island, not edge):
## first the area's landmarks (largest blocks first), then round-robin at
## each block edge buildings with the front facing the street. A building is only
## placed if its footprint (rectangle from the model AABB, Blender xy)
## lies fully inside the block polygon (block = up to the back edge of the sidewalk) and
## intersects nothing else. The choice is deterministic from [param seed].

const AREA_MODELS: Dictionary = CityModelLists.AREA_MODELS
const INNER_MODELS: Dictionary = CityModelLists.INNER_MODELS
const LANDMARKS: Dictionary = CityModelLists.LANDMARKS
const FIXED: Dictionary = CityModelLists.FIXED
const MAX_PER_BLOCK: Dictionary = CityModelLists.MAX_PER_BLOCK
## Gap between neighboring buildings and search step along the edge (m).
const GAP := 1.0
const STEP := 2.0
## Shorter block edges get no buildings.
const MIN_EDGE := 6.0
## Inner rings from this block area (m²), offset per ring (m), number of rings.
const INNER_MIN_AREA := 4000.0
const INNER_STEP := 22.0
const INNER_RINGS := 3


## Working state of a planning run.
class Ctx:
	extends RefCounted
	var rects: Dictionary = {}
	var taken := FootprintGrid.new()
	var avoid: Array[PackedVector2Array] = []
	var anchors_used: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	var out: Array[GlbPlacement] = []
	## Same model never next to itself ([NeighbourIndex]).
	var twins := NeighbourIndex.new()
	var cover: StreetCover = null  # the built streets; null = only their bands count


## [rects]: "group/model" -> Rect2 of the footprint in Godot local xz
## (position = min x/z). [avoid]: areas without buildings (squares, islands).
static func plan(
	blocks: Array[BlockFinder.Block],
	rects: Dictionary,
	avoid: Array[PackedVector2Array],
	seed: int,
	cover: StreetCover = null
) -> Array[GlbPlacement]:
	var ctx := Ctx.new()
	ctx.cover = cover
	ctx.rects = rects
	ctx.avoid = avoid
	var usable := _usable(blocks)
	_place_fixed(ctx)
	_place_landmarks(usable, ctx)
	ctx.taken.add_all(avoid)
	for p: GlbPlacement in ctx.out:
		ctx.taken.add(p.footprint)
		ctx.twins.add(p.group + "/" + p.model, p.footprint)
	for i: int in usable.size():
		ctx.rng.seed = seed + i * 7919
		var b := usable[i]
		var q := CityQuarters.quarter_at(b.area_name, _centroid(b.polygon))
		_place_anchor(b, q, ctx)
		_fill_block(b, IndustryBusinesses.edge(b), q, ctx, true)
		for ring: BlockFinder.Block in BlockRings.inner(b, INNER_MIN_AREA, INNER_STEP, INNER_RINGS):
			var inner: Array = IndustryBusinesses.inner(ring, b)
			_fill_block(ring, inner, q, ctx, false)
	return ctx.out


## A large anchor building of the district (gasometer, theater …) goes into the block first.
static func _place_anchor(b: BlockFinder.Block, q: Dictionary, ctx: Ctx) -> void:
	var keys: Array = (q.get("anchors", []) as Array).filter(
		func(k: String) -> bool:
			return (
				ctx.rects.has(k)
				and (
					int(ctx.anchors_used.get(k, 0))
					< int(q.get("anchor_max", CityQuarters.ANCHOR_MAX))
				)
			)
	)
	if (
		keys.is_empty()
		or ctx.rng.randf() > float(q.get("anchor_chance", CityQuarters.ANCHOR_CHANCE))
	):
		return
	CityQuarters.shuffle(keys, ctx.rng)
	keys.sort_custom(
		func(a: String, c: String) -> bool:
			return int(ctx.anchors_used.get(a, 0)) < int(ctx.anchors_used.get(c, 0))
	)
	for key: String in keys:
		var p := _first_fit_on_block(b, key, ctx, ctx.taken)
		if p != null:
			ctx.out.append(p)
			ctx.taken.add(p.footprint)
			ctx.twins.add(key, p.footprint)
			ctx.anchors_used[key] = int(ctx.anchors_used.get(key, 0)) + 1
			return


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v / poly.size()
	return c


## Blocks with an area list, without islands and edge; largest first.
static func _usable(blocks: Array[BlockFinder.Block]) -> Array[BlockFinder.Block]:
	var out: Array[BlockFinder.Block] = []
	for b: BlockFinder.Block in blocks:
		if not b.outer and b.island.is_empty() and AREA_MODELS.has(b.area_name):
			out.append(b)
	out.sort_custom(
		func(a: BlockFinder.Block, c: BlockFinder.Block) -> bool: return a.area > c.area
	)
	return out


static func _place_landmarks(blocks: Array[BlockFinder.Block], ctx: Ctx) -> void:
	for area: String in LANDMARKS:
		for key: String in LANDMARKS[area]:
			if not ctx.rects.has(key):
				continue
			for b: BlockFinder.Block in blocks:
				if b.area_name != area:
					continue
				var taken := FootprintGrid.from(ctx.avoid, ctx.out)
				var p := _first_fit_on_block(b, key, ctx, taken)
				if p != null:
					ctx.out.append(p)
					break


static func _place_fixed(ctx: Ctx) -> void:
	for key: String in FIXED:
		if not ctx.rects.has(key):
			continue
		var spot: Array = FIXED[key]
		for k: int in int(spot[3]):
			var c: Vector2 = spot[0] + (spot[4] as Vector2) * k
			var p := place_at(key, ctx.rects[key], c, spot[1], spot[2])
			if not GlbPlacement.overlaps(p.footprint, ctx.avoid):
				ctx.out.append(p)


## Building [key] with its footprint center at [center], front facing [forward].
static func place_at(
	key: String, rect: Rect2, center: Vector2, forward: Vector2, area: String
) -> GlbPlacement:
	var right := Vector2(-forward.y, forward.x)
	var c := rect.get_center()
	var origin := center - right * c.x + forward * c.y
	var xf := GlbPlacement.frame(origin, right, forward, 0.0)
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	p.footprint = GlbPlacement.polygon_to_world(xf, rect_to_blender(rect))
	p.area_name = area
	return p


static func _first_fit_on_block(
	b: BlockFinder.Block, key: String, ctx: Ctx, taken: FootprintGrid
) -> GlbPlacement:
	var rect: Rect2 = ctx.rects[key]
	for i: int in b.polygon.size():
		var edge := _edge(b.polygon, i)
		var s := 0.0
		while s + rect.size.x <= edge[2]:
			var p := _try(b, key, rect, edge, s, taken, 0.0, ctx.cover)
			if p != null:
				return p
			s += STEP
	return null


static func _fill_block(
	b: BlockFinder.Block, candidates: Array, q: Dictionary, ctx: Ctx, street: bool
) -> void:
	var models: Array = candidates.filter(func(k: String) -> bool: return ctx.rects.has(k))
	if models.is_empty():
		return
	var corners: Array = (CityQuarters.CORNERS.get(b.area_name, []) as Array).filter(
		func(k: String) -> bool: return street and ctx.rects.has(k)
	)
	var used := {}
	for i: int in b.polygon.size():
		var edge := _edge(b.polygon, i)
		var shop := street and _faces_open(edge, ctx.avoid)
		var s := 0.0
		var last := ""
		while s < edge[2] - MIN_EDGE:
			var pool := models.filter(
				func(k: String) -> bool:
					return k != last and int(used.get(k, 0)) < int(MAX_PER_BLOCK.get(k, 999))
			)
			var w: Array = pool.map(
				func(k: String) -> float:
					return CityQuarters.weight(q, k, shop) * float(CityModelLists.RARE.get(k, 1.0))
			)
			var order := CityQuarters.weighted_order(pool, w, ctx.rng)
			if s == 0.0 and not corners.is_empty():
				order = corners.filter(func(k: String) -> bool: return k != last) + order
			var back := ctx.rng.randf() * float(CityModelLists.SETBACK.get(b.area_name, 0.0))
			var p := _try_models(b, order, ctx, edge, s, back if street else 0.0)
			if p == null:
				s += STEP
				continue
			ctx.out.append(p)
			ctx.taken.add(p.footprint)
			last = p.group + "/" + p.model
			ctx.twins.add(last, p.footprint)
			used[last] = int(used.get(last, 0)) + 1
			s += (ctx.rects[last] as Rect2).size.x + GAP + back


## Is there a square or an island in front of the edge (14 m outward)?
static func _faces_open(edge: Array, avoid: Array[PackedVector2Array]) -> bool:
	var mid: Vector2 = edge[0] + (edge[1] as Vector2) * (float(edge[2]) * 0.5)
	var probe: Vector2 = mid - (edge[3] as Vector2) * 14.0
	for poly: PackedVector2Array in avoid:
		if Geometry2D.is_point_in_polygon(probe, poly):
			return true
	return false


## First model of [order] that fits at [s] and has no twin next to it.
static func _try_models(
	b: BlockFinder.Block, order: Array, ctx: Ctx, edge: Array, s: float, back := 0.0
) -> GlbPlacement:
	for key: String in order:
		var p := _try(b, key, ctx.rects[key], edge, s, ctx.taken, back, ctx.cover)
		if p != null and not ctx.twins.clashes(key, p.footprint):
			return p
	return null


## Edge [i] as [start, e, length, n] (n points into the block).
static func _edge(poly: PackedVector2Array, i: int) -> Array:
	var a := poly[i]
	var c := poly[(i + 1) % poly.size()]
	var e := (c - a).normalized()
	var n := Vector2(-e.y, e.x)
	if not Geometry2D.is_point_in_polygon((a + c) * 0.5 + n * 0.5, poly):
		n = -n
	return [a, e, a.distance_to(c), n]


## Building [key] with its left edge at [s], front to the street; off the sidewalk ([BuildingApron.fit]).
static func _try(
	b: BlockFinder.Block,
	key: String,
	rect: Rect2,
	edge: Array,
	s: float,
	taken: FootprintGrid,
	back := 0.0,
	cover: StreetCover = null
) -> GlbPlacement:
	if s + rect.size.x > edge[2] + 0.01:
		return null
	var n: Vector2 = edge[3]
	var forward := -n
	var right := Vector2(-forward.y, forward.x)
	var along: Vector2 = edge[0] + (edge[1] as Vector2) * s
	if right.dot(edge[1]) < 0.0:
		along += (edge[1] as Vector2) * rect.size.x
	var fit := BuildingApron.fit(
		b, along - right * rect.position.x - n * rect.position.y, n, rect, back, cover
	)
	if fit.is_empty():
		return null
	if taken.overlaps(fit["world"]):
		return null
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = fit["xf"]
	p.footprint = fit["world"]
	p.area_name = b.area_name
	p.setback = back + float(fit["push"])
	if float(fit["push"]) > 0.0:
		p.pave = BuildingApron.strip(p.footprint, forward, p.setback)
	return p


## Godot local rectangle (xz) as a Blender xy polygon (y = −z).
static func rect_to_blender(r: Rect2) -> PackedVector2Array:
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	return PackedVector2Array(
		[Vector2(x0, -z0), Vector2(x1, -z0), Vector2(x1, -z1), Vector2(x0, -z1)]
	)
