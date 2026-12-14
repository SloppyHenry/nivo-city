extends SceneTree
## Walks a stair house with real step lengths and reports height jumps per step.
##   godot --headless --path . --script tools/dev/innenraum/treppen_probe.gd -- [key]

const FLOOD := preload("res://tools/dev/innenraum/innen_flut.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var key := args[0] if args.size() > 0 else "altstadt/haus_baecker"
	var cat := InteriorCatalog.load_file()
	var e := cat.entry(key)
	var scene := load(BuildingAssets.path(key)) as PackedScene
	var m := InteriorModel.from_scene(key, scene, e)
	print("levels ", m.stair_levels(), " floors ", m.floors, " fh ", m.floor_height)
	var data := m.floor_data(0, false)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = (data["formen"] as Array)[0]
	body.add_child(cs)
	var w := Node3D.new()
	root.add_child(w)
	w.add_child(body)
	await physics_frame
	await physics_frame
	var space := w.get_world_3d().direct_space_state
	var d: Dictionary = e["tueren"][0]
	var start: Vector3 = d["pos"] - (d["richtung"] as Vector3) * 1.5
	start.y = float(InteriorBody.floor_at(space, start, 1.0))
	var box := func(p: Vector3) -> bool: return m.bounds.grow(-0.2).has_point(p) or p.y < 0.6
	var f: Dictionary = FLOOD.fill(space, start, box)
	print("flood ", f)
	# Re-run flood to collect cells, then step test.
	var cells := _cells(space, start, box)
	var lv := {}
	for p: Vector3 in cells:
		var k := snappedf(p.y, 0.25)
		lv[k] = int(lv.get(k, 0)) + 1
	var lk := lv.keys()
	lk.sort()
	for k: float in lk:
		if lv[k] > 20:
			print("level %.2f: %d" % [k, lv[k]])
	var hist := {}
	var bad := 0
	for p: Vector3 in cells:
		for a: int in 4:
			var dir := Vector3(cos(a * TAU / 16), 0, sin(a * TAU / 16))
			for step: float in [0.2]:
				var q := InteriorBody.move(space, p, p + dir * step)
				var dy := q.y - p.y
				var k := snappedf(dy, 0.1)
				hist[k] = int(hist.get(k, 0)) + 1
				if absf(dy) > 0.4 and bad < 25:
					bad += 1
					print("JUMP %s -> %s dy %.2f" % [p, q, dy])
	var ks := hist.keys()
	ks.sort()
	for k: float in ks:
		print("dy %.1f: %d" % [k, hist[k]])
	quit()


func _cells(space: PhysicsDirectSpaceState3D, start: Vector3, box: Callable) -> Array[Vector3]:
	var step := 0.25
	var seen := {}
	var open: Array[Vector3] = [start]
	var head := 0
	while head < open.size() and open.size() < 150000:
		var p := open[head]
		head += 1
		for d: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var q := InteriorBody.move(space, p, p + d * step)
			if Vector2(q.x - p.x, q.z - p.z).length() < step * 0.8 or not box.call(q):
				continue
			var k := Vector3i(roundi(q.x / step), roundi(q.y * 4.0), roundi(q.z / step))
			if not seen.has(k):
				seen[k] = true
				open.append(q)
	return open
