class_name PartLayers
extends RefCounted
## Teile aus verschiedenen Testbögen können Flächen an derselben Stelle haben (Z-Fighting).
## Bei gleicher Lage gewinnt die obere Schicht; die untere verliert diese Flächen.

## Halbe Voxel (1,25 cm), wie in der Passprüfung.
const Q := 80.0
## [oben, unten]: wer bei gleicher Lage sichtbar bleibt. Kleid und Overall liegen über dem
## Oberteil, normale Hosen darunter (siehe [method order]).
const PAIRS: Array = [
	["jacke", "oberteil"],
	["jacke", "hose"],
	["jacke", "schuhe"],
	["oberteil", "schuhe"],
	["hose", "schuhe"],
]
const OVER_TOP: Array[String] = ["kleid", "overall"]


## Paare für die aktuelle Konfiguration, inklusive Kopfteile über dem Monitor
## (kopfteil_0 ist die Kopfbedeckung, falls es eine gibt, und liegt über den Haaren).
static func order(parts: Dictionary, keys: Array) -> Array:
	var out: Array = PAIRS.duplicate()
	if str(parts.get("hose", "")) in OVER_TOP:
		out.append(["hose", "oberteil"])
	else:
		out.append(["oberteil", "hose"])
	out.append(["kopfteil_0", "kopfteil_1"])
	for k: String in keys:
		if k.begins_with("kopfteil_"):
			out.append([k, "kopf"])
			out.append([k, "oberteil"])
			out.append([k, "jacke"])
	return out


## Wendet [method order] auf [param meshes] (Schlüssel → ArrayMesh) an, gibt neue Meshes zurück.
static func resolve(parts: Dictionary, meshes: Dictionary) -> Dictionary:
	var out: Dictionary = meshes.duplicate()
	for pair: Array in order(parts, meshes.keys()):
		if out.has(pair[0]) and out.has(pair[1]):
			out[pair[1]] = without(out[pair[1]], cells(out[pair[0]]))
	return out


## Flächenschwerpunkte im Raster.
static func cells(mesh: ArrayMesh) -> Dictionary:
	var found := {}
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, idx.size(), 3):
			found[_cell(pos, idx, t)] = true
	return found


## Kopie von [param mesh] ohne Dreiecke, deren Schwerpunkt in [param taken] liegt.
static func without(mesh: ArrayMesh, taken: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	var changed := false
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t: int in range(0, idx.size(), 3):
			if not taken.has(_cell(pos, idx, t)):
				keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
		changed = changed or keep.size() != idx.size()
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var n: int = out.get_surface_count() - 1
		out.surface_set_material(n, mesh.surface_get_material(s))
		out.surface_set_name(n, mesh.surface_get_name(s))
	return out if changed else mesh


static func _cell(pos: PackedVector3Array, idx: PackedInt32Array, t: int) -> Vector3i:
	var c: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) * (Q / 3.0)
	return Vector3i(roundi(c.x), roundi(c.y), roundi(c.z))
