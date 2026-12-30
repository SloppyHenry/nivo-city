class_name InteriorBake
extends Resource
## Mesh data of the meshes an interior needs, stored in a file, so the game
## never has to read them back from the graphics memory (about 16 ms per surface in
## the running game). Written by `tools/dev/innenraum/innen_backen.gd`.

const DIR := "res://resources/interiors/bake/"

## Mesh index (in [method InteriorMesh.all_meshes]) -> per surface the arrays.
@export var surfaces: Dictionary = {}
## Mesh index -> vertex count per surface, to notice a changed model.
@export var counts: Dictionary = {}


static func path(model_key: String) -> String:
	return DIR + model_key.replace("/", "_") + ".res"


## The meshes an interior of this scene needs: [[index, mesh], …] ([param root] unchanged).
static func needed(root: Node) -> Array:
	var all := InteriorMesh.all_meshes(root)
	var meshes: Array[ArrayMesh] = []
	var inner := InteriorMesh.part(root, InteriorMesh.INNEN)
	var shell := InteriorMesh.part(root, InteriorMesh.AUSSEN)
	var furniture := InteriorMesh.part(root, InteriorMesh.MOEBEL) if inner != null else null
	for mesh: ArrayMesh in [inner, shell, furniture]:
		if mesh != null:
			meshes.append(mesh)
	for mi: MeshInstance3D in InteriorStill.nodes(root):
		meshes.append(mi.mesh as ArrayMesh)
	for mesh: ArrayMesh in InteriorCellar.meshes(root):
		if not meshes.has(mesh):
			meshes.append(mesh)
	if inner == null:
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := (node as MeshInstance3D).mesh as ArrayMesh
			if mesh != null and not String(node.name).ends_with("_fern") and not meshes.has(mesh):
				meshes.append(mesh)
	var out := []
	for mesh: ArrayMesh in meshes:
		out.append([all.find(mesh), mesh])
	return out


## Whether a bake file exists for [param model_key].
static func exists(model_key: String) -> bool:
	return ResourceLoader.exists(path(model_key))


## Mesh -> surfaces for all meshes of [param root] the bake file covers (thread-safe).
static func read_for(root: Node, model_key: String) -> Dictionary:
	var out := {}
	var bake := load_for(model_key)
	if bake == null:
		return out
	for pair: Array in needed(root):
		var baked: Variant = bake.surfaces_of(int(pair[0]), pair[1])
		if baked != null:
			out[pair[1]] = baked
	return out


## Loaded bake of [param model_key] or null.
static func load_for(model_key: String) -> InteriorBake:
	var p := path(model_key)
	return ResourceLoader.load(p) as InteriorBake if ResourceLoader.exists(p) else null


## [[arrays, material], …] of mesh [param index], null if missing or no longer matching.
func surfaces_of(index: int, mesh: ArrayMesh) -> Variant:
	if not surfaces.has(index):
		return null
	var list: Array = surfaces[index]
	if list.size() != mesh.get_surface_count():
		return null
	var out := []
	for s: int in list.size():
		var arrays: Array = list[s]
		if (
			(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			!= mesh.surface_get_array_len(s)
		):
			return null
		out.append([arrays, mesh.surface_get_material(s)])
	return out
