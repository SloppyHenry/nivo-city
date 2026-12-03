extends SceneTree
## B5: Bild einer Straße am Hang (Damm/Einschnitt), schräge Kamera. Braucht ein Fenster:
##   godot --path . --script tools/dev/abnahme/b5_hang.gd
## Schreibt .gyro_tmp/shots/b5_hang_boeschung.png. Untypisiert (--script).

var _bm: Node
var _t: Object


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	_bm = current_scene.get_node("BuildMode")
	_t = _bm.get("terrain")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	var spot := Vector2.ZERO
	var dir := Vector2.RIGHT
	for r: Object in _bm.get("roads").editor.plan.roads:
		var a: Vector3 = r.points[0]
		var b: Vector3 = r.points[r.points.size() - 1]
		var m := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
		if (
			Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z)) > 200.0
			and m.y > 550.0
			and _bm.get("map").bounds.grow(-250.0).has_point(m)
		):
			spot = m
			dir = (Vector2(b.x, b.z) - Vector2(a.x, a.z)).normalized()
			break
	_t.set_active(true)
	_t.brush.mode = 0
	_t.brush.radius = 70.0
	_t.brush.strength = 1.5
	var side := dir.orthogonal()
	_t.motion(spot + side * 40.0)
	_t.press()
	for i: int in 0 if OS.get_environment("NOPAINT") != "" else 30:
		_t.motion(spot + side * 40.0 + dir * (float(i) - 15.0) * 4.0)
		_t.process()
		await process_frame
	_t.release()
	var n := 0
	while (_t.is_busy() or _t.view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3000:
		await process_frame
		n += 1
	var nr := 0
	for r: Object in _bm.get("roads").editor.plan.roads:
		var near := false
		for p: Vector3 in r.points:
			if Vector2(p.x, p.z).distance_to(spot) < 160.0:
				near = true
		if near:
			nr += 1
			var q: Vector3 = r.points[r.points.size() / 2]
			print(
				(
					"B5 HANGDBG road %s y %.1f ground %.1f pts %d"
					% [r.get("id"), q.y, _t.field.height_at(q.x, q.z), r.points.size()]
				)
			)
	print("B5 HANGDBG nroads %d" % nr)
	var cam: Camera3D = _bm.get("cam")
	cam.call("jump_to", spot, 60.0)
	var base := Vector3(spot.x, 0.0, spot.y)
	cam.position = (
		base + Vector3(side.x * -50.0, 28.0, side.y * -50.0) + Vector3(dir.x, 0, dir.y) * 60.0
	)
	cam.look_at(base + Vector3(side.x * 10.0, 3.0, side.y * 10.0))
	await create_timer(1.0).timeout
	for i: int in 10:
		await process_frame
	root.get_texture().get_image().save_png(
		(
			"res://.gyro_tmp/shots/b5_hang_"
			+ ("flach" if OS.get_environment("NOPAINT") != "" else "boeschung")
			+ ".png"
		)
	)
	cam.position = base + Vector3(side.x * -30.0, 90.0, side.y * -30.0)
	cam.look_at(base + Vector3(side.x * 5.0, 0.0, side.y * 5.0) + Vector3(dir.x, 0, dir.y) * 20.0)
	for i: int in 10:
		await process_frame
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/b5_hang_oben.png")
	print(
		(
			"B5 HANG fertig, Höhe an Spot %.1f, Seite %.1f"
			% [
				_t.field.height_at(spot.x, spot.y),
				_t.field.height_at(spot.x + side.x * 70.0, spot.y + side.y * 70.0)
			]
		)
	)
	quit()
