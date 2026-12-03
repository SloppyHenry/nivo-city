class_name InteriorMesh
extends RefCounted
## Innenraum-Geometrie aus einem Gebäude-GLB (GI.3): holt `_innen` und
## `_aussen`, schneidet Etagen (Dreiecke, die das Höhenband berühren) und zählt
## Dreiecke. Rein: erzeugt nur Meshes, keine Nodes im Baum.

const INNEN := "_innen"
const AUSSEN := "_aussen"
## Toleranz an den Bandkanten (m), damit Boden- und Deckenflächen dazugehören.
const EPS := 0.01
const ATTRS: Array[int] = [
	Mesh.ARRAY_VERTEX,
	Mesh.ARRAY_NORMAL,
	Mesh.ARRAY_TANGENT,
	Mesh.ARRAY_COLOR,
	Mesh.ARRAY_TEX_UV,
	Mesh.ARRAY_TEX_UV2,
]


## Das Mesh des ersten Nachfahren, dessen Name auf [suffix] endet; null ohne.
static func part(root: Node, suffix: String) -> ArrayMesh:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).ends_with(suffix):
			return (node as MeshInstance3D).mesh as ArrayMesh
	return null


## Nur-Innen-Modell (Wohnungen, `aufteilung="innen"`): alle Meshes zusammen.
static func all_meshes(root: Node) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.push_front(root)
	for node: Node in nodes:
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh != null:
			out.append(mesh)
	return out


static func triangle_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var n := 0
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		n += (idx.size() if not idx.is_empty() else verts.size()) / 3
	return n


## Teil von [mesh] mit allen Dreiecken, deren Höhen [y0, y1] berühren.
## Materialien bleiben je Fläche erhalten; leere Flächen entfallen.
static func slice(mesh: Mesh, y0: float, y1: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	if mesh == null:
		return out
	for s: int in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var keep := _band_indices(arrays, y0 - EPS, y1 + EPS)
		if keep.is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _compact(arrays, keep))
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	return out


## Etage eines Punkts bei [height] je Etage (Boden je Etage leicht erhöht).
static func floor_of(y: float, height: float, floors: int) -> int:
	return clampi(floori((y + 0.1) / height), 0, maxi(floors - 1, 0))


## Indizes (je drei ein Dreieck) aller Dreiecke, die das Band berühren.
static func _band_indices(arrays: Array, lo: float, hi: float) -> PackedInt32Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		idx = PackedInt32Array(range(verts.size()))
	var keep := PackedInt32Array()
	for t: int in range(0, idx.size() - 2, 3):
		var a := verts[idx[t]].y
		var b := verts[idx[t + 1]].y
		var c := verts[idx[t + 2]].y
		if minf(a, minf(b, c)) <= hi and maxf(a, maxf(b, c)) >= lo:
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
	return keep


## Neue Flächen-Arrays nur mit den benutzten Scheiteln (umnummeriert).
static func _compact(arrays: Array, keep: PackedInt32Array) -> Array:
	var remap := {}
	var order := PackedInt32Array()
	var new_idx := PackedInt32Array()
	new_idx.resize(keep.size())
	for i: int in keep.size():
		var old := keep[i]
		if not remap.has(old):
			remap[old] = order.size()
			order.append(old)
		new_idx[i] = remap[old]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a: int in ATTRS:
		if arrays[a] != null:
			out[a] = _pick(arrays[a], order, 4 if a == Mesh.ARRAY_TANGENT else 1)
	out[Mesh.ARRAY_INDEX] = new_idx
	return out


## Wählt Einträge [order] aus einem Packed-Array ([stride] Werte je Scheitel).
static func _pick(src: Variant, order: PackedInt32Array, stride: int) -> Variant:
	var dst: Variant = src.duplicate()
	dst.resize(order.size() * stride)
	for i: int in order.size():
		for k: int in stride:
			dst[i * stride + k] = src[order[i] * stride + k]
	return dst
