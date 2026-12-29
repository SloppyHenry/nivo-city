extends "res://tools/dev/ubahn/metro_look.gd"
## Pictures of the cars at a platform and inside, in the light of the station: the cars of today,
## then every kind of [MetroStock]. Untyped (--script).

## Largest turn between two cars: 15 m of car on the tightest curve allowed (60 m, inner lane 58 m).
const BEND := 15.0 / 58.0


func _ride() -> void:
	var hall: Object = _metro.layout.halls[0]
	for h: Object in _metro.layout.halls:
		if h.name == _arg("halt", "Friesenplatz"):
			hall = h
	var stairs: Object = _stairs(hall)
	var top: Vector3 = stairs.xf * Vector3(0, 0, -7.5)
	_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _leave_home()
	_modes.put(Vector2(top.x, top.z), 0.0, PlayerModeSwitch.Mode.FUSS)
	await _seconds(10.0)
	var foot: Vector3 = stairs.xf * Vector3(0, -5, 8.0)
	_modes.avatar.position = _metro.walk.put_in_station(hall)
	await _seconds(3.0)
	var side := signf((hall.xf.affine_inverse() * foot).x)
	for t: Node in _metro.trains:
		t.queue_free()
	_metro.trains.clear()
	_metro.walk.trains.clear()
	await _seconds(2.0)
	_world.get_node("Hud").visible = false
	_modes.avatar.visible = false
	var x: float = side * MetroLayout.LANE
	var only := _arg("art", "")
	for kind: String in ["alt"] + Array(MetroStock.KINDS):
		if only.is_empty() or kind in only.split(","):
			await _kind_pictures(kind, hall.xf, x, side)


func _kind_pictures(kind: String, at: Transform3D, x: float, side: float) -> void:
	var root := Node3D.new()
	_metro.add_child(root)
	root.global_transform = at * Transform3D(Basis.IDENTITY, Vector3(x, 0, 4.2))
	if kind == "alt":
		_old(root, "alt_endwagen", 0.0)
		_old(root, "alt_mittelwagen", 15.0)
	else:
		var cars := _pair(root, kind, Transform3D(Basis.IDENTITY, Vector3(0, 0, 15)))
		if kind == "modern":
			await _moods(at, x, cars)
	await _seconds(1.0)
	var n := kind + "_"
	await _view(
		n + "1",
		null,
		at * Vector3(x + side * 2.0, 2.45, -6.9),
		at * Vector3(x + side * 0.45, 1.9, -3.0)
	)
	await _view(n + "2", null, at * Vector3(x + side * 4.6, 2.55, -1.6), at * Vector3(x, 2.0, 2.4))
	await _view(n + "3", null, at * Vector3(x + 0.25, 2.55, 8.9), at * Vector3(x, 2.08, -1.0))
	await _view(
		n + "4", null, at * Vector3(x + 0.72, 2.66, -1.76), at * Vector3(x - 0.25, 1.72, -3.0)
	)
	if kind != "alt":
		await _view(
			n + "5", null, at * Vector3(x + 0.1, 2.0, 5.3), at * Vector3(x - 0.15, 3.0, 0.4)
		)
		await _view(n + "6", null, at * Vector3(x + 0.12, 2.42, 9.75), at * Vector3(x, 2.0, 12.6))
		await _view(
			n + "8", null, at * Vector3(x + 0.42, 2.76, 3.4), at * Vector3(x + 0.53, 2.89, 2.74)
		)
		await _view(
			n + "11", null, at * Vector3(x - 0.45, 2.35, 4.6), at * Vector3(x + 1.1, 2.0, 2.0)
		)
		for c: Node in root.get_children():
			c.queue_free()
		var bend := Transform3D(Basis(Vector3.UP, BEND), Vector3(0, 0, 7.5))
		_pair(root, kind, bend * Transform3D(Basis.IDENTITY, Vector3(0, 0, 7.5)), 1.0)
		await _seconds(0.5)
		await _view(n + "7", null, at * Vector3(x + 0.12, 2.42, 9.75), at * Vector3(x, 2.0, 12.6))
		await _view(
			n + "10", null, at * Vector3(x + 0.45, 2.5, 2.86), at * Vector3(x + 1.2, 2.5, 2.2)
		)
		await _view(
			n + "12",
			null,
			at * Vector3(x + side * 3.2, 2.5, 8.6),
			at * Vector3(x + side * 1.2, 1.7, 11.8)
		)
		for c: Node in root.get_children():
			c.queue_free()
		# Into a curve: the ends also move sideways, here as far as the tightest track allows.
		var shift := Transform3D(Basis(Vector3.UP, 0.129), Vector3(0.40, 0, 7.5))
		_pair(root, kind, shift * Transform3D(Basis.IDENTITY, Vector3(0, 0, 7.5)))
		await _seconds(0.5)
		await _view(
			n + "9", null, at * Vector3(x + 0.0, 2.42, 9.75), at * Vector3(x + 0.2, 1.9, 12.6)
		)
		for c: Node in root.get_children():
			c.queue_free()
		var far := _pair(root, kind, Transform3D(Basis.IDENTITY, Vector3(0, 0, 15)))
		for car: Object in far:
			car.show_for(100.0)
		await _seconds(0.5)
		await _view(
			n + "13", null, at * Vector3(x + side * 4.6, 2.55, -9.0), at * Vector3(x, 2.0, 2.4)
		)
	root.queue_free()
	await _seconds(0.3)


## End car and middle car at [param second], sashes open by [param open].
func _pair(root: Node3D, kind: String, second: Transform3D, open := 0.0) -> Array:
	var signs: Material = MetroStock.material(kind, "anzeige")
	var a := MetroCar.create(kind, MetroStock.END, null, MetroStock.NEON[kind])
	var b := MetroCar.create(kind, MetroStock.MIDDLE, null, MetroStock.NEON[kind])
	root.add_child(a)
	root.add_child(b)
	b.transform = second
	a.set_bellows(1.0, second * Transform3D(Basis.IDENTITY, Vector3(0, 0, -7.5)))
	var sashes := PackedFloat32Array()
	sashes.resize(12)
	if open > 0.0:
		sashes.fill(open)
	a.set_sashes(sashes)
	for car: Node3D in [a, b]:
		car.show_for(1.0)
		for z: float in [-3.2, 1.2, 5.4]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(0, 2.75, z)
			lamp.light_color = Color("ffb866") if kind == "nachtlinie" else Color("ffd49a")
			lamp.light_energy = 0.26 if kind == "nachtlinie" else 0.32
			lamp.omni_range = 4.0
			lamp.light_specular = 0.2
			car.add_child(lamp)
	return [a, b]


## The four pictures of the ceiling, with the light of the car in their color.
func _moods(at: Transform3D, x: float, cars: Array) -> void:
	var tints: Array[Color] = [Color("9fc4cc"), Color("f0c08a"), Color("9fd8cc"), Color("e8c0a0")]
	for mood: int in 4:
		for car: Object in cars:
			for n: Node in car.get_children():
				if n is OmniLight3D:
					n.light_color = tints[mood]
				elif n is MeshInstance3D:
					n.set_instance_shader_parameter(&"mood", mood)
		await _seconds(0.5)
		var from := Vector3(x + (0.25 if mood % 2 == 0 else -0.2), 2.3, 8.9)
		await _view("modern_2%d" % mood, null, at * from, at * Vector3(x, 2.35, -1.0))
	await _view(
		"modern_24", null, at * Vector3(x - 0.55, 2.2, 5.2), at * Vector3(x + 1.0, 2.85, 6.9)
	)


func _old(root: Node3D, file: String, z: float) -> void:
	var out := Node3D.new()
	root.add_child(out)
	out.position.z = z
	var line := Color("5fe6d8")
	var skip: Array[String] = [MetroKit.DOOR, MetroKit.FAR, MetroKit.GRIPS]
	var parts: Array = [MetroKit.mesh(file, line, "", skip)]
	for s: String in ["l", "r"]:
		for leaf: String in ["a", "b"]:
			parts.append(MetroKit.door_leaves(file, s, leaf, line))
	for m: Mesh in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(mi)
	var grips := MeshInstance3D.new()
	grips.mesh = MetroKit.mesh(file, line, MetroKit.GRIPS)
	grips.material_override = MetroKit.grips()
	out.add_child(grips)
