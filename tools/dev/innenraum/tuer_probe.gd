extends SceneTree
## Walks through a 0.90 m door opening from many offsets and angles with the real indoor
## movement ([InteriorBody]) and fails where the figure gets stuck or enters the wall.
##   godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/innenraum/tuer_probe.gd

const OPENING := 0.9
const STEP := 0.05
const STEPS := 120
const START := 1.013


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var w := Node3D.new()
	root.add_child(w)
	_box(w, Vector3(0, -0.1, 0), Vector3(12, 0.2, 12))
	for side: float in [-1.0, 1.0]:
		_box(w, Vector3(side * (OPENING * 0.5 + 2.0), 1.25, 0), Vector3(4, 2.5, 0.2))
	await physics_frame
	await physics_frame
	var space := w.get_world_3d().direct_space_state
	var bad := 0
	for off: float in [-0.4, -0.25, -0.1, 0.0, 0.1, 0.25, 0.4]:
		for lean: float in [0.0, 0.1, 0.25]:
			# Leaning toward the middle; straight ahead only the round edge guides the figure in.
			var dir := Vector3(-signf(off) * lean, 0, -1).normalized()
			var end := _walk(space, Vector3(off, 0, START), dir)
			if end.z > -0.5:
				bad += 1
				print("STUCK offset %.2f lean %.2f at %s" % [off, lean, end])
	# Straight into the wall: it holds, and at an angle the figure slides along it.
	var held := _walk(space, Vector3(2.0, 0, START), Vector3(0, 0, -1))
	var slid := _walk(space, Vector3(1.5, 0, START), Vector3(1, 0, -1).normalized(), 40)
	if held.z < 0.38 or absf(held.x - 2.0) > 0.05 or slid.z < 0.38 or slid.x < 2.3:
		bad += 1
		print("WALL held %s slid %s" % [held, slid])
	print("DOOR RESULT ", "ok" if bad == 0 else "%d failed" % bad)
	quit(0 if bad == 0 else 1)


func _walk(
	space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, steps := STEPS
) -> Vector3:
	var p := from
	for i: int in steps:
		p = InteriorBody.move(space, p, p + dir * STEP)
		if p.z < -0.6:
			break
	return p


func _box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxMesh.new()
	box.size = size
	shape.shape = box.create_trimesh_shape()  # like the rooms: walls are meshes
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
