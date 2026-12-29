@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends RefCounted
## What stands in the picture of a camera, by triangles at the stage the renderer picks. Houses
## hidden behind others count too: only the renderer knows the occluders.

## mesh -> [[triangles, error] per stage, surfaces]
static var _known := {}


## The [param count] heaviest kinds of meshes below [param top] seen by [param cam].
static func print_top(top: Node, cam: Camera3D, count: int) -> void:
	var by := {}
	for g: Node in top.find_children("*", "GeometryInstance3D", true, false):
		var mesh := _mesh(g)
		if mesh == null or not g.is_visible_in_tree() or not (g.layers & cam.cull_mask):
			continue
		var box: AABB = g.global_transform * g.get_aabb()
		var away := _distance(box, cam.global_position)
		if not _seen(box, cam) or g.cast_shadow == 3 or _out_of_range(g, box, cam):
			continue
		var n: int = g.multimesh.visible_instance_count if g is MultiMeshInstance3D else 1
		if n < 0:
			n = g.multimesh.instance_count
		var row: Array = by.get_or_add(_kind(g, top), [0, 0, 0, 0.0])
		row[0] += n * _triangles(mesh, away, cam)
		row[1] += mesh.get_surface_count()
		row[2] += 1
		row[3] += away
	var rows := []
	for key: String in by:
		var r: Array = by[key]
		rows.append([r[0] / 1000.0, r[1], r[2], r[3] / r[2], key])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in rows.slice(0, count):
		print("COST   %7.1f k tris  %5d calls  %5d nodes  mean %5.0f m  %s" % r)


static func _mesh(g: Node) -> Mesh:
	if g is MultiMeshInstance3D:
		return g.multimesh.mesh if g.multimesh != null else null
	return g.mesh if g is MeshInstance3D else null


## Below the scene: the top node and, for stacks of buildings, the model.
static func _kind(g: Node, top: Node) -> String:
	var path := String(top.get_path_to(g)).split("/")
	var name := path[mini(1, path.size() - 1)]
	if path[0] == "CityLife" and path.size() > 3:
		name += "/" + path[3 if path[2] in ["Poles", "Heads"] else 2]
	var cell := RegEx.create_from_string("_-?\\d+_-?\\d+")
	return "%s/%s" % [path[0], cell.sub(name, "", true).rstrip("0123456789")]


static func _distance(box: AABB, eye: Vector3) -> float:
	return eye.distance_to(eye.clamp(box.position, box.end))


static func _seen(box: AABB, cam: Camera3D) -> bool:
	for p: Plane in cam.get_frustum():
		if p.is_point_over(box.get_support(-p.normal)):
			return false
	return true


static func _out_of_range(g: Node, box: AABB, cam: Camera3D) -> bool:
	var far := cam.global_position.distance_to(box.get_center())
	return (
		far < g.visibility_range_begin
		or (0.0 < g.visibility_range_end and g.visibility_range_end < far)
	)


static func _triangles(mesh: Mesh, away: float, cam: Camera3D) -> int:
	if not _known.has(mesh):
		var all := []
		for s: int in mesh.get_surface_count():
			var data := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			var stages := [[int(data.get("index_count", data["vertex_count"])) / 3, 0.0]]
			var wide: int = 2 if data["vertex_count"] <= 65536 else 4
			for l: Dictionary in data.get("lods", []):
				stages.append([l["index_data"].size() / wide / 3, l["edge_length"]])
			all.append(stages)
		_known[mesh] = all
	var pixel := maxf(away, 0.01) * 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / 720.0
	var sum := 0
	for stages: Array in _known[mesh]:
		var least: int = stages[0][0]
		for s: Array in stages:
			if s[1] <= pixel:
				least = mini(least, s[0])
		sum += least
	return sum
