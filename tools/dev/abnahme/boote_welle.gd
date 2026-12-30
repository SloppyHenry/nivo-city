extends RefCounted
## Part of boote_test.gd (`welle`): the boat's waves at full speed from above, from the side and
## onto the bow, then past the party ship, whose hull throws them back. Untyped (--script).

const BOOT := 4
## The boat passes this far from the ship's middle line (m).
const PASS := 8.5
const RUN_UP := 34.0

var _hull: GDScript = load("res://src/world/terrain/water/waves/wave_hull.gd")


func run(test: Object, boat: Node3D) -> void:
	# One step of the wave field per picture, however slow the pictures are.
	Engine.max_physics_steps_per_frame = 2
	if OS.get_cmdline_user_args().has("bilder"):
		await _pictures(test, boat)
		return
	var goal: Vector2 = test.call("_middle", boat)
	test.call("_modes").call("put", goal, test.call("_along", goal), BOOT)
	test.call("_key", KEY_W, true)
	for i: int in 24:
		await test.call("_wait", 0.25)
		_measure(test, boat)
	print("BOOTE TEMPO %.1f m/s" % boat.physics.ahead)
	await _one_hull(test, boat, 90)
	await test.call("_side", boat, "welle_oben", Vector3(0.0, 17.0, -7.0), false)
	await test.call("_side", boat, "welle_innen", Vector3(0.0, 7.0, -1.5), false)
	await _dry_inside(test, boat)
	await test.call("_side", boat, "welle_seite", Vector3(8.5, 1.7, -2.0), false)
	await test.call("_side", boat, "welle_bug", Vector3(4.5, 2.4, 8.0), false)
	await test.call("_side", boat, "welle_heck", Vector3(-3.0, 3.5, -11.0), false)
	test.call("_key", KEY_W, false)
	await _past_the_ship(test, boat)


## The release pictures: inside, stern and above at full speed, at the party ship, from below,
## the wake of a slow boat; the wake in two strengths. Then the frame rate.
func _pictures(test: Object, boat: Node3D) -> void:
	await _start(test, boat)
	await test.call("_wait", 6.0)
	print("BOOTE TEMPO %.1f m/s" % boat.physics.ahead)
	await test.call("_side", boat, "welle_innen", Vector3(0.0, 7.0, -1.5), false)
	await _twice(test, boat, "welle_heck", Vector3(-3.0, 3.5, -11.0))
	await _twice(test, boat, "welle_oben", Vector3(0.0, 17.0, -7.0))
	test.call("_key", KEY_W, false)
	await _past_the_ship(test, boat)
	await _from_below(test, boat)
	await _start(test, boat)
	await _hold(test, boat, 4.0)
	print("BOOTE TEMPO %.1f m/s" % boat.physics.ahead)
	await _twice(test, boat, "langsam_heck", Vector3(-3.0, 3.5, -11.0))
	await _start(test, boat)
	await test.call("_wait", 6.0)
	await _rate(test, "volle Fahrt %.1f m/s" % boat.physics.ahead)
	test.call("_key", KEY_W, false)
	await _still_rate(test, boat)


func _start(test: Object, boat: Node3D) -> void:
	var goal: Vector2 = test.call("_middle", boat)
	test.call("_modes").call("put", goal, test.call("_along", goal), BOOT)
	test.call("_key", KEY_W, true)
	await test.process_frame


## Holds about 3.5 m/s for [param s] seconds.
func _hold(test: Object, boat: Node3D, s: float) -> void:
	var end := Time.get_ticks_msec() + s * 1000.0
	while Time.get_ticks_msec() < end:
		test.call("_key", KEY_W, boat.physics.ahead < 3.5)
		await test.process_frame


## The same view with the wake as in the game (_b) and stronger (_a).
func _twice(test: Object, boat: Node3D, name: String, off: Vector3) -> void:
	for strong: Array in [["_a", 1.0], ["_b", 0.6]]:
		_strength(test, strong[1])
		await test.call("_wait", 0.7)
		await test.call("_side", boat, name + strong[0], off, false)
	_strength(test, 0.6)


func _strength(test: Object, much: float) -> void:
	var trails: Array = test.root.find_children("*", "BoatTrail", true, false)
	if trails.is_empty():
		test.call("check", "Heckspur gefunden", false, "")
	for trail: Node in trails:
		var band := trail.get_child(0) as MeshInstance3D
		(band.material_override as ShaderMaterial).set_shader_parameter(&"strength", much)


## Pictures per second over 10 s without saving or checking, not held back by the screen.
func _rate(test: Object, name: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await test.call("_wait", 1.0)
	var from := Time.get_ticks_usec()
	var last := from
	var worst := 0
	var n := 0
	while Time.get_ticks_usec() - from < 10_000_000:
		await test.process_frame
		n += 1
		worst = maxi(worst, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
	var info := "BOOTE BILDRATE %s: %.1f je s, längstes Bild %.0f ms"
	print(info % [name, n / ((last - from) / 1e6), worst / 1000.0])


## Frame rate looking at still water 45 m along the bank from the boat.
func _still_rate(test: Object, boat: Node3D) -> void:
	await test.call("_wait", 4.0)
	var at := Vector3(boat.global_position.x + 45.0, float(boat.surface), boat.global_position.z)
	var cam: Camera3D = test.get("_cam")
	var back: Camera3D = (test.call("_sv") as SubViewport).get_camera_3d()
	cam.make_current()
	cam.look_at_from_position(at + Vector3(0.0, 2.5, 9.0), at + Vector3(0.0, 0.8, 0.0))
	await _rate(test, "stilles Wasser")
	back.make_current()


## A diver's look at the lying hull, with the same water look as the player's camera has.
func _from_below(test: Object, boat: Node3D) -> void:
	var goal: Vector2 = test.call("_middle", boat)
	test.call("_modes").call("put", goal, test.call("_along", goal), BOOT)
	await test.call("_wait", 3.0)
	var deep := _depth(test, goal)
	test.call("check", "tief genug für den Blick von unten", deep > 2.2, "%.1f m" % deep)
	var look: GDScript = load("res://src/world/terrain/water/underwater_haze.gd")
	var haze: Node = look.call("attach", test.get("_cam"))
	var went: Array[bool] = [false]
	haze.connect("submerged_changed", func(on: bool) -> void: went[0] = went[0] or on)
	await test.call("_side", boat, "von_unten", Vector3(3.5, -1.1, -4.5))
	test.call("check", "Kamera unter Wasser", went[0], "")
	haze.queue_free()
	# The look from below had taken the water surface out of this camera's view.
	var layer: int = load("res://src/world/environment/city_mirror.gd").WATER_LAYER
	(test.get("_cam") as Camera3D).set_cull_mask_value(layer, true)


## Prints at which height the water stands over the floor in front of the back seat, and how far
## the hole lies ahead of the boat: by the last step of each wave field, and as drawn.
func _measure(test: Object, boat: Node3D) -> void:
	var spot: Vector3 = boat.global_transform * Vector3(0.0, 0.5, -2.0)
	var drawn := Vector2(boat.global_position.x, boat.global_position.z)
	var way := Vector2(sin(boat.rotation.y), cos(boat.rotation.y))
	var info := "BOOTE LOCH %.1f m/s, Bild %.3f s, Bug hoch %.1f Grad, Wasser über Boden %.2f m"
	info = (
		info
		% [
			boat.physics.ahead,
			test.root.get_process_delta_time(),
			-boat.rotation_degrees.x,
			boat.surface - spot.y
		]
	)
	for mesh: String in _waters(test, spot):
		info += ", " + mesh
	for field: Object in test.root.find_children("*", "WaveField", true, false):
		var hulls: Array = field.sources.hulls
		info += ", Feld läuft %s" % field.running
		info += " leer" if hulls.is_empty() else " %.2f m" % _ahead(hulls[0], drawn, way)
	var entries: Array = test.get("_query").get("bodies").call("entries")
	var now: Array = _hull.call("holes", entries, drawn)
	print(info + ", gezeichnet %.2f m" % _ahead(now[0][0], drawn, way))


static func _ahead(hole: Vector4, at: Vector2, way: Vector2) -> float:
	return (Vector2(hole.x, hole.y) - at).dot(way)


## Every water surface at [param p] with its height over that point.
static func _waters(test: Object, p: Vector3) -> Array[String]:
	var tool: GDScript = load("res://tools/dev/abnahme/boote_wasser.gd")
	var out: Array[String] = []
	for node: Node in test.root.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if inst.mesh == null or inst.mesh.get_surface_count() == 0 or not inst.is_visible_in_tree():
			continue
		var mat := inst.material_override as ShaderMaterial
		if mat == null:
			mat = inst.mesh.surface_get_material(0) as ShaderMaterial
		if mat == null or mat.shader == null or not mat.shader.resource_path.contains("/water/"):
			continue
		var at := inst.global_transform.affine_inverse() * p
		var tris := inst.mesh.get_faces()
		for i: int in range(0, tris.size(), 3):
			var y: float = tool.call("_height", tris[i], tris[i + 1], tris[i + 2], at)
			if not is_nan(y):
				var file := mat.shader.resource_path.get_file()
				out.append("%s/%s %.2f" % [inst.name, file, y - at.y])
				break
	return out


## In every one of [param frames] pictures the water shader gets exactly one hull at the boat, also
## when a picture takes over half a second. The other hulls (berths, party ship) lie elsewhere.
func _one_hull(test: Object, boat: Node3D, frames: int) -> void:
	var bodies: Object = test.get("_query").get("bodies")
	var fields: Array = test.root.find_children("*", "WaveField", true, false)
	var bad := 0
	for i: int in frames:
		await test.process_frame
		if i % 30 == 10:
			OS.delay_msec(700)
		var now: Array = _hull.call(
			"holes", bodies.call("entries"), Vector2(boat.global_position.x, boat.global_position.z)
		)
		var here := 0
		for k: int in 4:
			var at := Vector2(now[0][k].x, now[0][k].y)
			var off := at.distance_to(Vector2(boat.global_position.x, boat.global_position.z))
			here += int(now[0][k].z > 0.0 and off < 3.0)
		bad += int(here != 1 or (fields[0].holes[0] as Projection)[0].z <= 0.0)
	var info := (
		"%d Bilder, %d ohne, %.1f m/s, %d Wellenfeld"
		% [frames, bad, boat.physics.ahead, fields.size()]
	)
	test.call("check", "in jedem Bild ein Loch am Boot", bad == 0 and fields.size() == 1, info)


## The same frozen picture with and without the water: whatever changes in the boat is water.
func _dry_inside(test: Object, boat: Node3D) -> void:
	for i: int in 6:
		await test.process_frame
		_measure(test, boat)
	test.paused = true
	await test.call("_side", boat, "innen_mit_wasser", Vector3(0.0, 7.0, -1.5), false)
	var hidden: Array[GeometryInstance3D] = []
	for node: Node in test.root.find_children("*", "GeometryInstance3D", true, false):
		var inst := node as GeometryInstance3D
		var mat := inst.material_override as ShaderMaterial
		if mat == null and inst is MeshInstance3D and (inst as MeshInstance3D).mesh != null:
			var mesh := (inst as MeshInstance3D).mesh
			mat = (
				mesh.surface_get_material(0) as ShaderMaterial
				if mesh.get_surface_count() > 0
				else null
			)
		if mat != null and mat.shader != null and mat.shader.resource_path.contains("/water/"):
			if inst.visible:
				hidden.append(inst)
				inst.visible = false
	print("BOOTE LOCH ohne %d Wasserflächen" % hidden.size())
	await test.call("_side", boat, "innen_ohne_wasser", Vector3(0.0, 7.0, -1.5), false)
	for inst: GeometryInstance3D in hidden:
		inst.visible = true
	test.paused = false


## Along the outer side of the party ship at full speed.
func _past_the_ship(test: Object, boat: Node3D) -> void:
	var hull: Node3D = test.root.find_child("Rumpf0", true, false)
	test.call("check", "Partyschiff meldet sich", hull != null, "")
	if hull == null:
		return
	var out := Vector2(hull.global_basis.x.x, hull.global_basis.x.z)
	var middle := Vector2(hull.global_position.x, hull.global_position.z)
	if _depth(test, middle + out * PASS) < _depth(test, middle - out * PASS):
		out = -out
	var way := Vector2(-out.y, out.x)
	var from := middle + out * PASS - way * RUN_UP
	test.call("_modes").call("put", from, atan2(way.x, way.y), BOOT)
	test.call("_key", KEY_W, true)
	for i: int in 900:
		await test.process_frame
		if (boat.physics.position - middle).dot(way) > 1.0:
			break
	var off: float = (boat.physics.position - middle).dot(out)
	test.call("check", "am Partyschiff entlang", absf(off - PASS) < 2.0, "%.1f m" % off)
	var bodies: Object = test.get("_query").get("bodies")
	var near := 0
	for e: Object in bodies.call("entries"):
		near += int(e.body == hull or e.body == boat)
	test.call("check", "Schiff und Boot im Wasser gemeldet", near == 2, "%d" % near)
	var side := signf(Vector2(boat.global_basis.x.x, boat.global_basis.x.z).dot(out))
	await test.call("_side", boat, "partyschiff_oben", Vector3(side * 10.0, 15.0, -8.0), false)
	await _twice(test, boat, "partyschiff_seite", Vector3(side * 7.0, 3.0, -12.0))
	test.call("_key", KEY_W, false)


func _depth(test: Object, at: Vector2) -> float:
	return test.get("_query").call("at", at).depth
