class_name TerrainMesh
extends RefCounted
## Geländegitter für einen Plan mit [TerrainHeight] (Kronhöhe) und Normalen
## für geneigte Flächen. Das Gitter liegt [const SINK] m unter dem Gelände,
## damit Straßen und Wege darüber sichtbar bleiben. Böschungen an Einschnitten
## und Dämmen fehlen noch (siehe `docs/pakete/kronhoehe_konzept.md`).

## Halbe Kantenlänge des Gitters in m.
const HALF := 2400.0
## Zellgröße in m.
const CELL := 30.0
## Absenkung unter das Gelände in m.
const SINK := 0.25


## Gitter über [-HALF, HALF]² mit Höhen aus [ground].
static func build(ground: GroundHeight) -> StreetMesher.Surface:
	var surf := StreetMesher.Surface.new()
	var n := int(2.0 * HALF / CELL)
	for i: int in n:
		for j: int in n:
			var x0 := -HALF + i * CELL
			var z0 := -HALF + j * CELL
			surf.add_quad(
				_v(ground, x0, z0),
				_v(ground, x0 + CELL, z0),
				_v(ground, x0 + CELL, z0 + CELL),
				_v(ground, x0, z0 + CELL)
			)
	return surf


static func _v(ground: GroundHeight, x: float, z: float) -> Vector3:
	return Vector3(x, ground.height_at(x, z) - SINK, z)


## Glatte Normalen je Ecke aus den Dreiecken; nach oben gedreht, damit Fahrbahn
## und Gelände unabhängig von der Dreiecksrichtung hell sind. Ebene Flächen
## ergeben genau [constant Vector3.UP].
static func normals(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(verts.size())
	out.fill(Vector3.ZERO)
	for t: int in range(0, indices.size() - 2, 3):
		var a := verts[indices[t]]
		var n := (verts[indices[t + 1]] - a).cross(verts[indices[t + 2]] - a)
		if n.y < 0.0:
			n = -n
		for k: int in 3:
			out[indices[t + k]] += n
	for v: int in out.size():
		out[v] = out[v].normalized() if out[v].length_squared() > 1e-12 else Vector3.UP
	return out
