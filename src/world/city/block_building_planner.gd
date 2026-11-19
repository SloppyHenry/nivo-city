class_name BlockBuildingPlanner
extends RefCounted
## Setzt GLB-Stadtgebäude auf die normalen Blöcke (nicht Insel, nicht Rand):
## erst die Wahrzeichen des Gebiets (größte Blöcke zuerst), dann reihum an
## jeder Blockkante Gebäude mit der Front zur Straße. Ein Gebäude wird nur
## gesetzt, wenn sein Grundriss (Rechteck aus der Modell-AABB, Blender-xy)
## ganz im Blockpolygon liegt (Block = bis Gehweg-Hinterkante) und nichts
## anderes schneidet. Auswahl deterministisch aus [param seed].

const AREA_MODELS: Dictionary = CityModelLists.AREA_MODELS
const INNER_MODELS: Dictionary = CityModelLists.INNER_MODELS
const LANDMARKS: Dictionary = CityModelLists.LANDMARKS
const FIXED: Dictionary = CityModelLists.FIXED
const MAX_PER_BLOCK: Dictionary = CityModelLists.MAX_PER_BLOCK
## Abstand zwischen Nachbargebäuden und Suchschritt entlang der Kante (m).
const GAP := 1.0
const STEP := 2.0
## Kürzere Blockkanten bekommen keine Gebäude.
const MIN_EDGE := 6.0
const TOL_AREA := 0.5
## Innenringe ab dieser Blockfläche (m²), Versatz je Ring (m), Zahl der Ringe.
const INNER_MIN_AREA := 4000.0
const INNER_STEP := 22.0
const INNER_RINGS := 3


## Arbeitsstand eines Planungslaufs.
class Ctx:
	extends RefCounted
	var rects: Dictionary = {}
	var taken: Array[PackedVector2Array] = []
	var avoid: Array[PackedVector2Array] = []
	var anchors_used: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	var out: Array[GlbPlacement] = []


## [rects]: "gruppe/modell" -> Rect2 des Grundrisses in Godot-lokal xz
## (position = min x/z). [avoid]: Flächen ohne Gebäude (Plätze, Inseln).
static func plan(
	blocks: Array[BlockFinder.Block], rects: Dictionary, avoid: Array[PackedVector2Array], seed: int
) -> Array[GlbPlacement]:
	var ctx := Ctx.new()
	ctx.rects = rects
	ctx.avoid = avoid
	var usable := _usable(blocks)
	_place_fixed(rects, avoid, ctx.out)
	_place_landmarks(usable, rects, avoid, ctx.out)
	ctx.taken = avoid.duplicate()
	for p: GlbPlacement in ctx.out:
		ctx.taken.append(p.footprint)
	for i: int in usable.size():
		ctx.rng.seed = seed + i * 7919
		var b := usable[i]
		var q := CityQuarters.quarter_at(b.area_name, _centroid(b.polygon))
		_place_anchor(b, q, ctx)
		_fill_block(b, AREA_MODELS[b.area_name], q, ctx, true)
		for ring: BlockFinder.Block in BlockRings.inner(b, INNER_MIN_AREA, INNER_STEP, INNER_RINGS):
			var inner: Array = INNER_MODELS.get(ring.area_name, AREA_MODELS[ring.area_name])
			_fill_block(ring, inner, q, ctx, false)
	return ctx.out


## Ein großer Ankerbau des Quartiers (Gasometer, Theater …) zuerst in den Block.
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
	keys.shuffle()
	keys.sort_custom(
		func(a: String, c: String) -> bool:
			return int(ctx.anchors_used.get(a, 0)) < int(ctx.anchors_used.get(c, 0))
	)
	for key: String in keys:
		var p := _first_fit_on_block(b, key, ctx.rects[key], ctx.taken)
		if p != null:
			ctx.out.append(p)
			ctx.taken.append(p.footprint)
			ctx.anchors_used[key] = int(ctx.anchors_used.get(key, 0)) + 1
			return


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for v: Vector2 in poly:
		c += v / poly.size()
	return c


## Blöcke mit Gebietsliste, ohne Inseln und Rand; größte zuerst.
static func _usable(blocks: Array[BlockFinder.Block]) -> Array[BlockFinder.Block]:
	var out: Array[BlockFinder.Block] = []
	for b: BlockFinder.Block in blocks:
		if not b.outer and b.island.is_empty() and AREA_MODELS.has(b.area_name):
			out.append(b)
	out.sort_custom(
		func(a: BlockFinder.Block, c: BlockFinder.Block) -> bool: return a.area > c.area
	)
	return out


static func _place_landmarks(
	blocks: Array[BlockFinder.Block],
	rects: Dictionary,
	avoid: Array[PackedVector2Array],
	out: Array[GlbPlacement]
) -> void:
	for area: String in LANDMARKS:
		for key: String in LANDMARKS[area]:
			if not rects.has(key):
				continue
			for b: BlockFinder.Block in blocks:
				if b.area_name != area:
					continue
				var taken: Array[PackedVector2Array] = avoid.duplicate()
				for p: GlbPlacement in out:
					taken.append(p.footprint)
				var p := _first_fit_on_block(b, key, rects[key], taken)
				if p != null:
					out.append(p)
					break


static func _place_fixed(
	rects: Dictionary, avoid: Array[PackedVector2Array], out: Array[GlbPlacement]
) -> void:
	for key: String in FIXED:
		if not rects.has(key):
			continue
		var spot: Array = FIXED[key]
		for k: int in int(spot[3]):
			var c: Vector2 = spot[0] + (spot[4] as Vector2) * k
			var p := place_at(key, rects[key], c, spot[1], spot[2])
			if not GlbPlacement.overlaps(p.footprint, avoid):
				out.append(p)


## Gebäude [key] mit Grundrissmitte bei [center], Front in Richtung [forward].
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
	b: BlockFinder.Block, key: String, rect: Rect2, taken: Array[PackedVector2Array]
) -> GlbPlacement:
	for i: int in b.polygon.size():
		var edge := _edge(b.polygon, i)
		var s := 0.0
		while s + rect.size.x <= edge[2]:
			var p := _try(b, key, rect, edge, s, taken)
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
			var p := _try_models(b, order, ctx.rects, edge, s, ctx.taken, back if street else 0.0)
			if p == null:
				s += STEP
				continue
			ctx.out.append(p)
			ctx.taken.append(p.footprint)
			last = p.group + "/" + p.model
			used[last] = int(used.get(last, 0)) + 1
			s += (ctx.rects[last] as Rect2).size.x + GAP + back


## Liegt vor der Kante (14 m nach außen) ein Platz oder eine Insel?
static func _faces_open(edge: Array, avoid: Array[PackedVector2Array]) -> bool:
	var mid: Vector2 = edge[0] + (edge[1] as Vector2) * (float(edge[2]) * 0.5)
	var probe: Vector2 = mid - (edge[3] as Vector2) * 14.0
	for poly: PackedVector2Array in avoid:
		if Geometry2D.is_point_in_polygon(probe, poly):
			return true
	return false


static func _try_models(
	b: BlockFinder.Block,
	order: Array,
	rects: Dictionary,
	edge: Array,
	s: float,
	taken: Array[PackedVector2Array],
	back := 0.0
) -> GlbPlacement:
	for key: String in order:
		var p := _try(b, key, rects[key], edge, s, taken, back)
		if p != null:
			return p
	return null


## Kante [i] als [start, e, länge, n] (n zeigt ins Blockinnere).
static func _edge(poly: PackedVector2Array, i: int) -> Array:
	var a := poly[i]
	var c := poly[(i + 1) % poly.size()]
	var e := (c - a).normalized()
	var n := Vector2(-e.y, e.x)
	if not Geometry2D.is_point_in_polygon((a + c) * 0.5 + n * 0.5, poly):
		n = -n
	return [a, e, a.distance_to(c), n]


## Gebäude [key] mit linker Kante bei [s] auf der Kante; Front zur Straße.
static func _try(
	b: BlockFinder.Block,
	key: String,
	rect: Rect2,
	edge: Array,
	s: float,
	taken: Array[PackedVector2Array],
	back := 0.0
) -> GlbPlacement:
	if s + rect.size.x > edge[2] + 0.01:
		return null
	var n: Vector2 = edge[3]
	var forward := -n
	var right := Vector2(-forward.y, forward.x)
	var along: Vector2 = edge[0] + (edge[1] as Vector2) * s
	if right.dot(edge[1]) < 0.0:
		along += (edge[1] as Vector2) * rect.size.x
	var origin := along - right * rect.position.x - n * rect.position.y + n * back
	var xf := GlbPlacement.frame(origin, right, forward, b.base_height)
	var world := GlbPlacement.polygon_to_world(xf, rect_to_blender(rect))
	if GlbPlacement.outside_area(world, b.polygon) > TOL_AREA:
		return null
	if GlbPlacement.overlaps(world, taken):
		return null
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	p.footprint = world
	p.area_name = b.area_name
	p.setback = back
	return p


## Godot-lokales Rechteck (xz) als Blender-xy-Polygon (y = −z).
static func rect_to_blender(r: Rect2) -> PackedVector2Array:
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	return PackedVector2Array(
		[Vector2(x0, -z0), Vector2(x1, -z0), Vector2(x1, -z1), Vector2(x0, -z1)]
	)
