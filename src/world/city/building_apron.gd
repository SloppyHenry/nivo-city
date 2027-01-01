class_name BuildingApron
extends RefCounted
## Pavement between sidewalk and facade for buildings that had to move back
## from the street ([member GlbPlacement.pave]).

## A building that touches the real sidewalk (rounded corner, curve) moves
## back from the street in steps of this size (m) ...
const PUSH_STEP := 0.5
## ... at most this far.
const PUSH_MAX := 6.0
## Allowed area outside the block / buildable area (m²).
const TOL_AREA := 0.5


## Footprint of [rect] with origin [base] + [n] * (back + push) on block [b]
## (n points into the block): smallest push that keeps it off the sidewalk.
## {"xf", "world", "push"}, empty if it leaves the block or no push fits. [param cover]:
## the built streets (turning circles, rims of squares), also kept free.
static func fit(
	b: BlockFinder.Block,
	base: Vector2,
	n: Vector2,
	rect: Rect2,
	back: float,
	cover: StreetCover = null
) -> Dictionary:
	var forward := -n
	var right := Vector2(-forward.y, forward.x)
	var clear := b.clear if b.clear.size() >= 3 else b.polygon
	var push := 0.0
	while push <= PUSH_MAX + 0.01:
		var xf := GlbPlacement.frame(base + n * (back + push), right, forward, b.base_height)
		var world := GlbPlacement.polygon_to_world(xf, BlockBuildingPlanner.rect_to_blender(rect))
		if GlbPlacement.outside_area(world, b.polygon) > TOL_AREA:
			return {}
		if (
			GlbPlacement.outside_area(world, clear) <= TOL_AREA
			and (cover == null or not cover.blocks(world, b.base_height))
		):
			return {"xf": xf, "world": world, "push": push}
		push += PUSH_STEP
	return {}


## Strip in front of the footprint up to the sidewalk: the two corners
## furthest in [forward] plus [depth] m forward (reaching under the lowered edge, [StreetRim]).
static func strip(foot: PackedVector2Array, forward: Vector2, depth: float) -> PackedVector2Array:
	var order := Array(foot)
	order.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.dot(forward) > c.dot(forward))
	var f0: Vector2 = order[0]
	var f1: Vector2 = order[1]
	var reach := forward * (depth + 0.5)
	var poly := PackedVector2Array([f0, f1, f1 + reach, f0 + reach])
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	return poly


## Pavement strips ([member GlbPlacement.pave]) of buildings moved back from the
## street, just below the sidewalk top; null without any.
static func mesh(list: Array[GlbPlacement]) -> ArrayMesh:
	var surf := StreetMesher.Surface.new()
	for p: GlbPlacement in list:
		if p.pave.size() < 3:
			continue
		var y := p.transform.origin.y + StreetMesher.CURB_LIFT - 0.02
		var idx := Geometry2D.triangulate_polygon(p.pave)
		for t: int in range(0, idx.size(), 3):
			var a := p.pave[idx[t]]
			var b := p.pave[idx[t + 1]]
			var c := p.pave[idx[t + 2]]
			surf.add_tri(Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y))
	if surf.tris == 0:
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surf.verts
	arrays[Mesh.ARRAY_TEX_UV] = surf.uvs
	arrays[Mesh.ARRAY_INDEX] = surf.indices
	arrays[Mesh.ARRAY_NORMAL] = TerrainMesh.normals(surf.verts, surf.indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, GroundOpenings.cut(arrays))
	return mesh


## Hangs the paving of [param placements] under [param city].
static func add_to(city: Node3D, placements: Array[GlbPlacement]) -> void:
	var paving := mesh(placements)
	if paving == null:
		return
	var node := MeshInstance3D.new()
	node.name = "Vorplatz"
	node.mesh = paving
	node.material_override = RoadTextures.wet_slabs()
	city.add_child(node)
