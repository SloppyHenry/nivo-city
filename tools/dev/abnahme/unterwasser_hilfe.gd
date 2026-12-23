extends RefCounted
## Acceptance helper of unterwasser_test.gd.


## Grass blades standing in water (only reported: the greenery owns the grass field).
static func report(root: Node) -> void:
	for n: Node in root.find_children("GrassField", "MultiMeshInstance3D", true, false):
		var g := n as MultiMeshInstance3D
		var mm := g.multimesh
		var wet := 0
		var first := Vector3.ZERO
		for i: int in (
			mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		):
			var p := g.global_transform * mm.get_instance_transform(i).origin
			var w: WaterSample = WaterQuery.at(p)
			if w.wet() and p.y < w.level + 0.05:
				if wet == 0:
					first = p
				wet += 1
		print("UNTERWASSER GRAS im_wasser=%d von=%d erstes=%s" % [wet, mm.instance_count, first])


## Camera on the surface with a splash 1.5 m ahead (as from a jumper): the water line must
## follow the wave. Picture welle_linie[_einfach].
static func wave(t: SceneTree, cam: Camera3D, at: Vector3, tag: String, sv: SubViewport) -> void:
	var field: Node = null
	for n: Node in t.root.find_children("*", "WaveField", true, false):
		field = n
	if field == null or not field is WaveField:
		print("UNTERWASSER FEHLER welle: kein Wellenfeld")
		return
	var wf := field as WaveField
	var s: WaterSample = WaterQuery.at(at)
	var eye := Vector3(at.x, s.level, at.z)
	wf.focus_override = Vector2(eye.x, eye.z)
	cam.look_at_from_position(eye, eye + Vector3(0, -0.1, -1), Vector3.UP)
	for i: int in 3:
		wf.sources.burst(eye + Vector3(0, 0, -1.5), Vector3(0, -5, 0), 1.0)
		for k: int in 4:
			await t.process_frame
	await RenderingServer.frame_post_draw
	sv.get_texture().get_image().save_png("res://.tmp/shots/unterwasser/welle_linie%s.png" % tag)
	print("UNTERWASSER WELLE an %s laeuft=%s" % [eye, wf.running])
	wf.focus_override = null


## Water along a line (editor map): at the quay wall the look must not end before the wall,
## below the dam the level must be the river's. Lines UNTERWASSER SPUR name z=… pegel=… tief=….
static func trace(name: String, x: float, z0: float, z1: float, step: float) -> void:
	var out := PackedStringArray()
	var z := z0
	while (step > 0.0 and z <= z1) or (step < 0.0 and z >= z1):
		var s: WaterSample = WaterQuery.at(Vector2(x, z))
		out.append("%.0f:%s" % [z, "%.2f/%.1f" % [s.level, s.depth] if s.wet() else "trocken"])
		z += step
	print("UNTERWASSER SPUR %s x=%.0f %s" % [name, x, " ".join(out)])


## Quay wall of the basin and the river below the dam of the water works map.
static func editor_traces(on: bool) -> void:
	if not on:
		return
	trace("kaimauer", 230.0, 5.0, 30.0, 1.0)
	trace("damm", -225.0, 470.0, 400.0, -2.0)
