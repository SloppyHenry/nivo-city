extends RefCounted
## Scenarios of the swimming acceptance (schwimmen_test.gd): walk in, wade, swim, dive, get
## out; with the keyboard or the gamepad (events as the devices send them). Untyped calls
## into the test object ([code]test[/code]: _frames, _shot_side, _shot_play, check).

const DT := 1.0 / 60.0


## Keys of [param pad] (gamepad) or the keyboard for walking ahead, diving and rising.
static func press(what: String, on: bool, pad: bool) -> void:
	var ev: InputEvent
	match what:
		"vor":
			if pad:
				var m := InputEventJoypadMotion.new()
				m.axis = JOY_AXIS_LEFT_Y
				m.axis_value = -1.0 if on else 0.0
				ev = m
			else:
				ev = _key(KEY_W, on)
		"ab":
			ev = _button(JOY_BUTTON_RIGHT_STICK, on) if pad else _key(KEY_CTRL, on)
		"auf":
			ev = _button(JOY_BUTTON_A, on) if pad else _key(KEY_SPACE, on)
		"schnell":
			ev = _button(JOY_BUTTON_LEFT_STICK, on) if pad else _key(KEY_SHIFT, on)
	Input.parse_input_event(ev)


static func _key(code: Key, on: bool) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.keycode = code
	k.pressed = on
	return k


static func _button(b: JoyButton, on: bool) -> InputEventJoypadButton:
	var j := InputEventJoypadButton.new()
	j.button_index = b
	j.pressed = on
	return j


## Walks ahead until [param until] (Callable on the avatar) holds or [param secs] pass.
static func walk(test: Object, a: Node3D, pad: bool, secs: float, until: Callable) -> bool:
	press("vor", true, pad)
	var ok := false
	for i: int in int(secs / DT):
		await test.call("_frames", 1)
		if not pad and not Input.is_physical_key_pressed(KEY_W):
			# Another window took the focus: the engine then releases every key.
			print("SCHWIMMEN MESSUNG Taste verloren bei %s, Bild %d" % [a.position, i])
			press("vor", true, pad)
		if until.call(a):
			ok = true
			break
	press("vor", false, pad)
	await test.call("_frames", 2)
	return ok


static func posture(a: Node3D) -> int:
	return int(a.get("swim").get("posture"))


static func line(a: Node3D) -> String:
	var w: Object = a.get("swim").get("water")
	return (
		"y=%.2f haltung=%d pegel=%.2f grund=%.2f"
		% [a.position.y, posture(a), w.get("level"), w.get("bed")]
	)


## Picture from the side once the figure shows [param clip] past [param pos] s; a check that it
## does at all.
static func clip_shot(test: Object, a: Node3D, clip: StringName, pos: float, name: String) -> void:
	var cam: Camera3D = test.get("_cam")
	cam.make_current()
	var ok := false
	# From the side and a little behind: over the water, not in the quay ahead.
	var yaw: float = a.get("yaw")
	var off := Vector3(-cos(yaw), 0.0, sin(yaw)) * 3.6 - Vector3(sin(yaw), 0.0, cos(yaw)) * 0.8
	off.y = 1.3
	for i: int in 120:
		var at := a.global_position
		cam.look_at_from_position(at + off, at + Vector3(0, 0.6, 0), Vector3.UP)
		var ap: AnimationPlayer = a.get("body").get("player")
		if ap.current_animation == clip and ap.current_animation_position >= pos:
			ok = true
			break
		await test.call("_frames", 1)
	await RenderingServer.frame_post_draw
	var view: SubViewport = test.call("_sv")
	view.get_texture().get_image().save_png("res://.tmp/shots/schwimmen/%s.png" % name)
	test.call("check", "%s: Clip %s" % [name, clip], ok, line(a))


## The play camera must see the figure: above bed and bank, not in the ground behind a quay.
static func camera_free(test: Object, a: Node3D, name: String) -> void:
	var at: Vector3 = (a.get("camera") as Node3D).global_position
	var w: WaterSample = WaterQuery.at(at)
	var info := "kamera=%s boden=%.2f" % [at, w.bed]
	test.call("check", "%s: Kamera nicht im Boden" % name, at.y > w.bed, info)
	if posture(a) == 3:
		test.call("check", "%s: Kamera im Wasser" % name, w.wet() and at.y < w.level, info)


## Into the water from [param from] facing [param yaw]: wade, swim, dive, come up, and back out
## the way it came (turned round). [param tag] names the pictures.
static func swim_cycle(
	test: Object, modes: Node, from: Vector2, yaw: float, pad: bool, tag: String, wade := true
) -> void:
	modes.call("put", from, yaw, 1)
	await test.call("_frames", 30)
	var a: Node3D = modes.get("avatar")
	if wade:
		var waded: bool = await walk(
			test,
			a,
			pad,
			20.0,
			func(n: Node3D) -> bool:
				return posture(n) == 1 and n.get("swim").get("water").get("depth") > 0.7
		)
		test.call("check", "%s: waten" % tag, waded, line(a))
		if waded:
			press("vor", true, pad)
			await clip_shot(test, a, &"Wade_Walk", 0.3, "%s_waten" % tag)
			press("vor", false, pad)
	var swam: bool = await walk(test, a, pad, 20.0, func(n: Node3D) -> bool: return posture(n) == 2)
	await walk(test, a, pad, 1.5, func(_n: Node3D) -> bool: return false)
	test.call("check", "%s: schwimmen" % tag, swam, line(a))
	if swam:
		press("vor", true, pad)
		await test.call("_frames", 40)
		await clip_shot(test, a, &"Swim_Crawl", 0.3, "%s_schwimmen_seite" % tag)
		await test.call("_shot_play", a, "%s_schwimmen_spiel" % tag)
		camera_free(test, a, "%s_schwimmen_spiel" % tag)
		press("vor", false, pad)
		await clip_shot(test, a, &"Swim_Tread", 0.5, "%s_treten" % tag)
	press("ab", true, pad)
	await clip_shot(test, a, &"Dive_Down", 0.45, "%s_abtauchen" % tag)
	await test.call("_frames", 60)
	test.call("check", "%s: tauchen" % tag, posture(a) == 3, line(a))
	await test.call("_shot_side", a, "%s_tauchen" % tag)
	await test.call("_shot_play", a, "%s_tauchen_spiel" % tag)
	camera_free(test, a, "%s_tauchen_spiel" % tag)
	press("ab", false, pad)
	var up := false
	for i: int in 900:
		await test.call("_frames", 1)
		if posture(a) == 2:
			up = true
			break
	test.call("check", "%s: taucht von selbst auf" % tag, up, line(a))
	await clip_shot(test, a, &"Dive_Up", 0.6, "%s_auftauchen" % tag)
	a.call("place", Vector2(a.position.x, a.position.z), yaw + PI)
	a.get("camera").call("reset_behind", yaw + PI)
	var climbs := func(n: Node3D) -> bool:
		return n.get("swim").call("is_climbing") or posture(n) == 0
	await walk(test, a, pad, 40.0, climbs)
	if a.get("swim").call("is_climbing"):
		await clip_shot(test, a, &"Climb_Out", 0.3, "%s_hochziehen" % tag)
	var out: bool = await walk(test, a, pad, 40.0, func(n: Node3D) -> bool: return posture(n) == 0)
	test.call("check", "%s: Ausstieg" % tag, out, line(a) + " ufer_y=%.2f" % a.position.y)
	if out and not wade:
		await test.call("_shot_side", a, "%s_ausstieg" % tag)


## Fixed things of the city (houses, furniture, parked cars, lamps, trees) standing in the
## water: centre over water and bottom less than 0.3 m above the level. Things on bridges are
## higher and do not count. Prints counts per group and the first places.
static func things_in_water(scene: Node3D) -> void:
	var hits := {}
	var seen := 0
	for g: Node in scene.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.layers != 1 or not gi.is_visible_in_tree():
			continue
		for box: AABB in _boxes(gi):
			if box.size.x > 40.0 or box.size.z > 40.0:
				continue
			seen += 1
			var c := box.get_center()
			var w: WaterSample = WaterQuery.at(c)
			if w.wet() and box.position.y < w.level + 0.3:
				var key := _group(gi, scene)
				if not hits.has(key):
					hits[key] = []
				(hits[key] as Array).append(Vector2(c.x, c.z).round())
	print("SCHWIMMEN BESTAND geprueft=%d im_wasser=%d" % [seen, _total(hits)])
	for k: String in hits:
		print(
			(
				"SCHWIMMEN BESTAND %s: %d z.B. %s"
				% [k, (hits[k] as Array).size(), (hits[k] as Array).slice(0, 4)]
			)
		)


static func _boxes(gi: GeometryInstance3D) -> Array[AABB]:
	var out: Array[AABB] = []
	var mm := gi as MultiMeshInstance3D
	if mm != null and mm.multimesh != null and mm.multimesh.mesh != null:
		var local := mm.multimesh.mesh.get_aabb()
		var n := mm.multimesh.visible_instance_count
		for i: int in mm.multimesh.instance_count if n < 0 else n:
			out.append(mm.global_transform * mm.multimesh.get_instance_transform(i) * local)
	elif gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
		out.append(gi.global_transform * (gi as MeshInstance3D).mesh.get_aabb())
	return out


static func _group(n: Node, scene: Node3D) -> String:
	var path := str(scene.get_path_to(n)).split("/")
	return "/".join(path.slice(0, mini(2, path.size() - 1)))


static func _total(hits: Dictionary) -> int:
	var t := 0
	for v: Array in hits.values():
		t += v.size()
	return t
