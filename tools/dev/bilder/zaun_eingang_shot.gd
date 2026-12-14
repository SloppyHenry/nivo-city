extends SceneTree
## Entrances next to the industry fence: images from in front of the gaps the fence
## leaves for building doors. Writes .tmp/shots/zaun_eingang_<n>.png.
##   godot --path . --resolution 1600x900 -s res://tools/dev/bilder/zaun_eingang_shot.gd
## Dynamically typed (autoloads).

var _f: int = 0
var _cam: Camera3D = null
var _jobs: Array = []
var _n: int = 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_f += 1
	if _f < 400:
		return false
	if _cam == null:
		_plan()
	if _jobs.is_empty():
		return true
	_cam.make_current()
	if _f % 40 == 0:
		var job: Array = _jobs[0]
		_cam.look_at_from_position(job[0], job[1])
	elif _f % 40 == 39:
		var path := "res://.tmp/shots/zaun_eingang_%d.png" % _n
		root.get_texture().get_image().save_png(path)
		print("SHOT ", path)
		_jobs.pop_front()
		_n += 1
	return false


func _plan() -> void:
	_cam = Camera3D.new()
	_cam.fov = 70.0
	var life: Node = root.find_child("CityLife", true, false)
	life.get_parent().add_child(_cam)
	var plan: CityPlan = CityPlan.load_or_plan(CityBuildings.PLAN)
	var doors := DoorClearance.build(plan.placements)
	var hgt := GroundHeight.new()
	var seen: Array[Vector2] = []
	for line: PackedVector2Array in plan.fences:
		for e: Vector2 in [line[0], line[line.size() - 1]]:
			if not doors.blocks(Vector3(e.x, 0, e.y), 1.5):
				continue
			var dup := false
			for s: Vector2 in seen:
				if s.distance_to(e) < 10.0:
					dup = true
			if dup:
				continue
			seen.append(e)
			var dir := (line[1] - line[0]) if e == line[0] else (line[line.size() - 2] - e)
			var out := Vector2(-dir.y, dir.x).normalized()
			var y: float = hgt.height_at(e.x, e.y)
			var tgt := Vector3(e.x, y + 1.5, e.y)
			for s: float in [1.0, -1.0]:
				var p := e + out * 9.0 * s
				_jobs.append([Vector3(p.x, y + 2.5, p.y), tgt])
			if seen.size() >= 4:
				break
		if seen.size() >= 4:
			break
	print("ZAUN-EINGAENGE ", seen.size(), " ", seen)
