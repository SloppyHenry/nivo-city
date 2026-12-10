extends SceneTree
## Street level images of the street furniture in the real city:
## stop sign, trash can and street name sign from the roadway, plus the closest
## lamp pair and one lamp from the road. Writes .tmp/shots/strasse_<name>.png and prints the smallest lamp
## spacing. Needs a window:
##   godot --path . -s res://tools/dev/bilder/furniture_world_shot.gd
## Dynamically typed (autoloads).

const PROPS: Array[String] = ["schild_stop", "muelleimer", "strassenschild", "schild_tempo30"]

var _f: int = 0
var _cam: Camera3D = null
var _jobs: Array = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f < 400:
		return false
	if _jobs.is_empty() and _cam == null:
		_plan()
	if _jobs.is_empty():
		return true
	_cam.make_current()
	if _f % 30 == 0:
		var job: Array = _jobs.pop_front()
		root.get_texture().get_image().save_png("res://.tmp/shots/strasse_%s.png" % job[0])
		if not _jobs.is_empty():
			_aim(_jobs[0])
	return false


func _plan() -> void:
	var life: Variant = _find(root, "CityLife")
	_cam = Camera3D.new()
	_cam.fov = 60.0
	(life.get_parent() as Node).add_child(_cam)
	_cam.make_current()
	for prop: String in PROPS:
		var t: Variant = _first(root, "Furn_" + prop)
		if t != null:
			var tr: Transform3D = t
			var face: Vector3 = -tr.basis.z.normalized()
			var look := 2.4 if prop.begins_with("s") else 0.9
			_jobs.append(
				[prop, tr.origin + face * 2.2 + Vector3.UP * 1.5, tr.origin + Vector3.UP * look]
			)
	if life != null:
		var pos: Array = life.lamps.layout.positions
		var best := INF
		var pair := [Vector3.ZERO, Vector3.ZERO]
		for i: int in pos.size():
			for j: int in range(i + 1, mini(pos.size(), i + 400)):
				var d: float = (pos[i] as Vector3).distance_to(pos[j])
				if d < best:
					best = d
					pair = [pos[i], pos[j]]
		print("LAMPEN ", pos.size(), " kleinster Abstand ", best)
		var lamp: Vector3 = pos[pos.size() / 2]
		var arm: Vector3 = life.lamps.layout.facings[pos.size() / 2]
		_jobs.append(["laterne", lamp + arm * 7.0 + Vector3.UP * 1.7, lamp + Vector3.UP * 3.0])
		var mid: Vector3 = (pair[0] + pair[1]) * 0.5
		_jobs.append(["laternen", mid + Vector3(6.0, 3.0, 6.0), mid + Vector3.UP * 2.0])
	if not _jobs.is_empty():
		_aim(_jobs[0])


func _aim(job: Array) -> void:
	_cam.position = job[1]
	_cam.look_at(job[2])


func _find(n: Node, name: String) -> Variant:
	if n.name == name:
		return n
	for c: Node in n.get_children():
		var r: Variant = _find(c, name)
		if r != null:
			return r
	return null


## First instance transform below a node whose name starts with [prefix].
func _first(n: Node, prefix: String) -> Variant:
	if String(n.name).begins_with(prefix) or prefix == "":
		var mm: Variant = _mm(n)
		if mm != null:
			return mm
	for c: Node in n.get_children():
		var r: Variant = _first(c, prefix)
		if r != null:
			return r
	return null


func _mm(n: Node) -> Variant:
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh != null:
		var m: MultiMesh = (n as MultiMeshInstance3D).multimesh
		if m.instance_count > 0:
			return (n as MultiMeshInstance3D).global_transform * m.get_instance_transform(0)
	for c: Node in n.get_children():
		var r: Variant = _mm(c)
		if r != null:
			return r
	return null
