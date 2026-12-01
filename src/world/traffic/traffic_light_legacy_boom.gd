class_name TrafficLightLegacyBoom
extends RefCounted
## Übergang für das erste Ampelmodell (B16-Stand): Dort läuft der Ausleger
## entlang der Blickrichtung (lokal -Z) und der Ursprung liegt zwischen Mast und
## Signalkopf. Der Einbau erwartet: Ursprung am Mastfuß, Ausleger entlang
## [b]+X[/b], Schauseite -Z. Diese Klasse formt Gehäuse und Lampen-Offsets
## entsprechend um. Ein Modell mit Root-Extra `ausleger_achse = "+x"` (Wunsch
## B96) braucht das nicht; dann kann die Datei weg.

## Root-Extra eines Modells, das die Einbau-Regel schon erfüllt.
const AXIS_KEY := &"ausleger_achse"
const AXIS_VALUE := "+x"
## Mastmitte im alten Modell.
const OLD_MAST := Vector3(0.025, 0.0, 1.475)
## Mitte des Signalkopfs am Ende des Auslegers im alten Modell.
const OLD_HEAD := Vector3(0.025, 0.0, -1.525)
## Ab dieser Höhe gehören Dreiecke zu Ausleger oder Kopf (Mastkopf: bis 3,95 m).
const ARM_MIN_Y := 3.99
## Bis zu diesem z gehört ein hohes Dreieck zum Signalkopf am Ende.
const HEAD_MAX_Z := -1.35

## Wohin ein Dreieck wandert.
enum Part { POLE, ARM, HEAD }


## Ob die GLB-Instanz noch umgeformt werden muss.
static func needed(root: Node3D) -> bool:
	return str(GlbMeta.extras(root).get(AXIS_KEY, "")) != AXIS_VALUE


## Neue Lage eines Punkts im Teil [part].
static func move(v: Vector3, part: Part) -> Vector3:
	match part:
		Part.HEAD:
			return v - OLD_HEAD + Vector3(TrafficLayout.ARM_LENGTH, 0.0, 0.0)
		Part.ARM:
			return _turn(v - OLD_MAST)
		_:
			return v - OLD_MAST


## Das umgeformte Gehäuse: gleiche Oberflächen und Materialien.
static func adapt_mesh(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arrays := _adapt_surface(mesh.surface_get_arrays(s))
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out


## Viertelkreis um den Mast: lokal -Z wird +X.
static func _turn(v: Vector3) -> Vector3:
	return Vector3(-v.z, v.y, v.x)


## Teil eines Dreiecks aus seinen drei Ecken.
static func _part_of(a: Vector3, b: Vector3, c: Vector3) -> Part:
	if minf(a.y, minf(b.y, c.y)) < ARM_MIN_Y:
		return Part.POLE
	if maxf(a.z, maxf(b.z, c.z)) <= HEAD_MAX_Z:
		return Part.HEAD
	return Part.ARM


## Jede Ecke nach dem Teil ihres Dreiecks verschieben; die Flächen der
## Voxel-Meshes teilen keine Ecken über Teile hinweg (eigene Normalen).
static func _adapt_surface(arrays: Array) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var parts := PackedInt32Array()
	parts.resize(verts.size())
	for t: int in range(0, index.size(), 3):
		var part := _part_of(verts[index[t]], verts[index[t + 1]], verts[index[t + 2]])
		for j: int in 3:
			parts[index[t + j]] = part
	for i: int in verts.size():
		verts[i] = move(verts[i], parts[i] as Part)
		if parts[i] == Part.ARM:
			normals[i] = _turn(normals[i])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	return arrays
