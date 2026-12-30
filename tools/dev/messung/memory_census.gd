extends RefCounted
## Which meshes and MultiMeshes hold the graphics memory: MB per part of the scene
## ([method print_all]). A mesh counts for the first part that uses it; last come the meshes only
## kept by [BuildingNear].

const DEPTH := 4


static func print_all(root: Node) -> void:
	var seen := {}
	var sums := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children(true))
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			if not seen.has(mm):
				seen[mm] = true
				var floats := 12 + 4 * int(mm.use_colors) + 4 * int(mm.use_custom_data)
				_add(sums, _part(n, root) + " instances", mm.instance_count * floats * 4)
		if mesh != null and not seen.has(mesh):
			seen[mesh] = true
			_add(sums, _part(n, root), size_of(mesh))
	for key: String in BuildingNear._held:
		var held: BuildingNearMeshes = BuildingNear._held[key]
		for mesh: Mesh in [held.near, held.mid]:
			if mesh != null and not seen.has(mesh):
				seen[mesh] = true
				_add(sums, "near meshes only cached", size_of(mesh))
	var names := sums.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return sums[a][0] > sums[b][0])
	for name: String in names.slice(0, 40):
		print("CENSUS %8.1f MB %6d x  %s" % [sums[name][0] / 1048576.0, sums[name][1], name])


static func _add(sums: Dictionary, name: String, bytes: int) -> void:
	var was: Array = sums.get(name, [0, 0])
	sums[name] = [was[0] + bytes, was[1] + 1]


## Path of [param n] below [param root] without numbers, at most [constant DEPTH] names.
static func _part(n: Node, root: Node) -> String:
	var digits := RegEx.create_from_string("[-_]?[0-9]+")
	var names: PackedStringArray = []
	for name: String in str(root.get_path_to(n)).split("/"):
		names.append(digits.sub(name, "", true))
	var from := maxi(0, names.find("SubViewport") + 1)
	var out := "/".join(names.slice(from, from + DEPTH))
	for end: String in ["_fern", "_schatten", "_mitte", "_schnee"]:
		if names[-1].ends_with(end) or names[-1] == "Teil" + end:
			out = "/".join(names.slice(from, from + 3)) + "/*" + end
			break
	if out.contains("Buildings/") and not out.contains("*"):
		out = "Scene3D/Buildings/* " + n.get_class()
	return out


## Bytes of [param mesh] on the graphics card.
static func size_of(mesh: Mesh) -> int:
	var bytes := 0
	for i: int in RenderingServer.mesh_get_surface_count(mesh.get_rid()):
		var s := RenderingServer.mesh_get_surface(mesh.get_rid(), i)
		for what: String in ["vertex_data", "attribute_data", "skin_data", "index_data"]:
			bytes += (s.get(what, PackedByteArray()) as PackedByteArray).size()
		for lod: Dictionary in s.get("lods", []):
			bytes += (lod.get("index_data", PackedByteArray()) as PackedByteArray).size()
	return bytes
