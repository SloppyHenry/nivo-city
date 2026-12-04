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
## Abstand je Schichtstufe nach außen (m): fast deckungsgleiche Flächen verschiedener Teile
## liegen so in fester Reihenfolge und flimmern nicht, auch nicht in Bewegung.
const LIFT := 0.0015
## Stufe je Teil (siehe [method rank]); Kopf = Körper = 0.
const RANKS: Dictionary = {"kopf": 0, "schuhe": 1, "hose": 2, "oberteil": 3, "jacke": 4}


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
	var accs: Array = out.keys().filter(func(k: String) -> bool: return k.begins_with("acc_"))
	accs.sort()
	for key: String in out:
		var step := rank(parts, key, accs)
		if step > 0:
			out[key] = lifted(out[key], step * LIFT)
	return out


## Schichtstufe: Kleid/Overall über dem Oberteil, Kopfteile (Haare, Hut) und Accessoires
## ganz außen (jedes Accessoire eine eigene Stufe in [param accs]),
## kopfteil_0 (Kopfbedeckung) über kopfteil_1.
static func rank(parts: Dictionary, key: String, accs: Array = []) -> int:
	if key == "hose" and str(parts.get("hose", "")) in OVER_TOP:
		return 4
	if key.begins_with("kopfteil_"):
		return 7 - mini(key.trim_prefix("kopfteil_").to_int(), 2)
	if key.begins_with("acc_"):
		return 8 + maxi(accs.find(key), 0)
	return int(RANKS.get(key, 0))


## Kopie von [param mesh], jede Ecke um [param amount] entlang der gemittelten Normale aller
## Ecken an derselben Stelle (so reißen Würfelkanten nicht auf).
static func lifted(mesh: ArrayMesh, amount: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nor: Variant = arrays[Mesh.ARRAY_NORMAL]
		if nor is PackedVector3Array and (nor as PackedVector3Array).size() == pos.size():
			arrays[Mesh.ARRAY_VERTEX] = _push(pos, nor as PackedVector3Array, amount)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(s, mesh.surface_get_material(s))
		out.surface_set_name(s, mesh.surface_get_name(s))
	return out


static func _push(
	pos: PackedVector3Array, nor: PackedVector3Array, amount: float
) -> PackedVector3Array:
	var sum := {}
	for i: int in pos.size():
		var k := Vector3i((pos[i] * 10000.0).round())
		sum[k] = (sum.get(k, Vector3.ZERO) as Vector3) + nor[i]
	var out := PackedVector3Array(pos)
	for i: int in pos.size():
		var n: Vector3 = sum[Vector3i((pos[i] * 10000.0).round())]
		if n.length_squared() > 1e-8:
			out[i] = pos[i] + n.normalized() * amount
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
