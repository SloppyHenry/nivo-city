class_name TerrainMesh
extends RefCounted
## Terrain grid for a plan with [TerrainHeight] (Kronhöhe) and normals
## for sloped surfaces. The grid lies [const SINK] m below the terrain,
## so streets and paths above stay visible. With [ConformedHeight]
## it follows the cuts and embankments of the streets.

## Half edge length of the grid in m.
const HALF := 2400.0
## Cell size in m (fine enough for slopes to look smooth).
const CELL := 10.0
## Sinking below the terrain in m.
const SINK := 0.25


## Grid over [-half, half]² with heights from [ground]; corners are shared.
static func build(
	ground: GroundHeight, cell: float = CELL, half: float = HALF
) -> StreetMesher.Surface:
	var surf := StreetMesher.Surface.new()
	var n := int(2.0 * half / cell)
	for i: int in n + 1:
		for j: int in n + 1:
			var x := -half + i * cell
			var z := -half + j * cell
			surf.verts.append(Vector3(x, ground.height_at(x, z) - SINK, z))
			surf.uvs.append(Vector2(x, z))
	var flip := StreetMesher.Surface.turn(surf.verts[0], surf.verts[n + 1], surf.verts[n + 2]) < 0.0
	for i: int in n:
		for j: int in n:
			var v := i * (n + 1) + j
			var q := PackedInt32Array([v, v + n + 1, v + n + 2, v, v + n + 2, v + 1])
			if flip:
				q = PackedInt32Array([v, v + n + 2, v + n + 1, v, v + 1, v + n + 2])
			surf.indices.append_array(q)
	surf.tris = 2 * n * n
	return surf


## Smooth normals per corner from the triangles; turned upward, so roadway
## and terrain are lit regardless of the triangle direction. Flat surfaces
## give exactly [constant Vector3.UP]. Upright ones, like the front of a curb, face the side
## they are drawn on.
static func normals(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(verts.size())
	out.fill(Vector3.ZERO)
	for t: int in range(0, indices.size() - 2, 3):
		var a := verts[indices[t]]
		var n := (verts[indices[t + 1]] - a).cross(verts[indices[t + 2]] - a)
		if n.y < 0.0 or n.y < StreetClip.UPRIGHT * n.length():
			n = -n
		for k: int in 3:
			out[indices[t + k]] += n
	for v: int in out.size():
		out[v] = out[v].normalized() if out[v].length_squared() > 1e-12 else Vector3.UP
	return out
