extends RefCounted
## Part of boote_test.gd (`welle`): the boat's waves at full speed from above, from the side and
## onto the bow, then past the party ship, whose hull throws them back. Untyped (--script).

const BOOT := 4
## The boat passes this far from the ship's middle line (m).
const PASS := 8.5
const RUN_UP := 34.0


func run(test: Object, boat: Node3D) -> void:
	# One step of the wave field per picture, however slow the pictures are.
	Engine.max_physics_steps_per_frame = 2
	var goal: Vector2 = test.call("_middle", boat)
	test.call("_modes").call("put", goal, test.call("_along", goal), BOOT)
	test.call("_key", KEY_W, true)
	await test.call("_wait", 6.0)
	print("BOOTE TEMPO %.1f m/s" % boat.physics.ahead)
	await test.call("_side", boat, "welle_oben", Vector3(0.0, 17.0, -7.0), false)
	await test.call("_side", boat, "welle_innen", Vector3(0.0, 7.0, -1.5), false)
	await _dry_inside(test, boat)
	await test.call("_side", boat, "welle_seite", Vector3(8.5, 1.7, -2.0), false)
	await test.call("_side", boat, "welle_bug", Vector3(4.5, 2.4, 8.0), false)
	await test.call("_side", boat, "welle_heck", Vector3(-3.0, 3.5, -11.0), false)
	test.call("_key", KEY_W, false)
	await _past_the_ship(test, boat)


## The same frozen picture with and without the water: whatever changes in the boat is water.
## Prints how far the hole in the surface lies ahead of the boat.
func _dry_inside(test: Object, boat: Node3D) -> void:
	var fields: Array = test.root.find_children("*", "WaveField", true, false)
	var way := Vector2(sin(boat.rotation.y), cos(boat.rotation.y))
	for i: int in 6:
		await test.process_frame
		var floor_y: float = (boat.global_transform * Vector3(0.0, 0.73, -1.9)).y
		var info := "BOOTE LOCH Bild %.3f s, Boden hinten %.2f m über dem Wasser, Felder:"
		info = info % [test.root.get_process_delta_time(), floor_y - boat.surface]
		for field: Object in fields:
			var hulls: Array = field.sources.hulls
			info += " %s" % field.running
			if not hulls.is_empty():
				var drawn := Vector2(boat.global_position.x, boat.global_position.z)
				info += " %.2f m vor dem Boot" % (Vector2(hulls[0].x, hulls[0].y) - drawn).dot(way)
		print(info)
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
	await test.call("_side", boat, "partyschiff_seite", Vector3(side * 7.0, 3.0, -12.0), false)
	test.call("_key", KEY_W, false)


func _depth(test: Object, at: Vector2) -> float:
	return test.get("_query").call("at", at).depth
