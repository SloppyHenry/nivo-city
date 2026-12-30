class_name HarbourLamps
extends RefCounted
## Street lamps on the quays of the harbour and at the turning circles beside it, which the lamps
## along the streets ([GraphLampLayout]) leave dark. The same on server and clients.

## A lamp on every third quay module, where cranes work (this close, m) on each one: at the land
## side, this far (m) from the outline of cranes and houses.
const QUAY_EVERY := 3
const WORK := 45.0
const QUAY_AT := Vector3(0.0, 0.0, 7.4)
const CLEAR := 1.0
## Turning circles this close to the harbour count; their lamps stand on the sidewalk.
const NEAR := 48.0
const LAMP_INSET := 0.5


## [param layout] without poles in front of [param doors], with the lamps of the harbour among
## [param placed].
static func add_to(
	layout: LampLayout,
	doors: DoorClearance,
	graph: StreetGraph,
	plan: StreetPlanData,
	placed: Array[GlbPlacement]
) -> LampLayout:
	layout = GraphLampLayout.clear_of_doors(layout, doors)
	var spots := quay_spots(placed)
	for c: Array in circles(graph, plan, placed):
		var side := Vector3(-c[1].z, 0.0, c[1].x)
		var off := StreetRules.CUL_RADIUS + maxf(StreetGraph.SIDEWALK_WIDTH[c[2]], 1.2) - LAMP_INSET
		for s: float in [-1.0, 1.0]:
			spots.append([c[0] + side * s * off, -side * s])
	if spots.is_empty():
		return layout
	var out := LampLayout.new()
	for i: int in layout.count():
		out.add(layout.positions[i], layout.facings[i], layout.kinds[i], layout.lies[i])
	for s: Array in spots:
		if not out.has_near(s[0], GraphLampLayout.MIN_SPACING):
			out.add(s[0], s[1], LampLayout.Kind.STANDARD)
	return out


## Lamps on the quays: [place, direction of the arm].
static func quay_spots(placed: Array[GlbPlacement]) -> Array[Array]:
	var out: Array[Array] = []
	var things: Array[GlbPlacement] = []
	var row := 0
	for p: GlbPlacement in placed:
		var key := YardModels.key_of(p)
		if HarbourModels.WALLS.has(key) or HarbourModels.EQUIPMENT.has(key):
			things.append(p)
	for p: GlbPlacement in placed:
		if YardModels.key_of(p) != HarbourModels.QUAYS[0]:
			continue
		row += 1
		var at := p.transform * QUAY_AT
		if (row % QUAY_EVERY == 1 or _works(things, at)) and not _blocked(things, at):
			out.append([at, -p.transform.basis.z.normalized()])
	return out


## true if a crane stands near [param at].
static func _works(things: Array[GlbPlacement], at: Vector3) -> bool:
	for p: GlbPlacement in things:
		var crane := HarbourModels.EQUIPMENT.has(YardModels.key_of(p))
		if crane and p.transform.origin.distance_to(at) < WORK:
			return true
	return false


## true if [param at] lies on the ground of one of [param things].
static func _blocked(things: Array[GlbPlacement], at: Vector3) -> bool:
	for p: GlbPlacement in things:
		var box := BuildingAssets.aabb(YardModels.key_of(p))
		var q := p.transform.affine_inverse() * at
		var ground := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		if ground.grow(CLEAR).has_point(Vector2(q.x, q.z)):
			return true
	return false


## Turning circles beside the harbour: [middle, direction of the street, its class].
static func circles(
	graph: StreetGraph, plan: StreetPlanData, placed: Array[GlbPlacement]
) -> Array[Array]:
	var near: Array[Vector3] = []
	for p: GlbPlacement in placed:
		if _is_harbour(YardModels.key_of(p)):
			near.append(p.transform.origin)
	var out: Array[Array] = []
	if near.is_empty():
		return out
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		var close := func(q: Vector3) -> bool: return q.distance_to(c.point) < NEAR
		if not near.any(close):
			continue
		for e: StreetGraph.Edge in graph.edges:
			var last := e.points.size() - 1
			for end: Array in [[0, 1], [last, last - 1]]:
				var at := e.points[end[0]]
				if Vector2(at.x - c.point.x, at.z - c.point.z).length() < 1.0:
					var way := e.points[end[1]] - at
					out.append([at, Vector3(way.x, 0.0, way.z).normalized(), e.cls])
	return out


static func _is_harbour(key: String) -> bool:
	return HarbourModels.WALLS.has(key) or HarbourModels.is_quay(key)
