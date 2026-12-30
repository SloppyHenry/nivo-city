extends RefCounted
## Part of boote_test.gd: where the hull lies against the water as it is drawn, measured on the
## visible water meshes themselves, not on what the water query says. Untyped (--script).

## Render layer of the water surfaces ([constant CityMirror.WATER_LAYER]).
const LAYER := 1 << 16
## Mist lies on the same layer above the water ([WaterMist]).
const MIST := "WasserNebel"
## Bow and stern of the keel (m from the middle of the boat).
const END := 3.2
## Off the keel (m): from here on it is the side of the hull.
const SIDE := 0.6


## Prints and checks the draught: at rest the hull's own, at speed the stern stays in.
static func measure(test: Object, boat: Node3D, name: String) -> void:
	var stern := _below(test, boat, -END)
	var middle := _below(test, boat, 0.0)
	var bow := _below(test, boat, END)
	var info := "Heck %.2f Mitte %.2f Bug %.2f m unter Wasser" % [stern, middle, bow]
	if name == "liegeplatz":
		test.call("check", "Tiefgang am " + name, absf(middle - 0.45) < 0.06, info)
	elif name.begins_with("schnelle_fahrt"):
		test.call("check", "Heck im Wasser, " + name, stern >= 0.2, info)
	else:
		print("BOOTE TIEFGANG %s %s" % [name, info])


## Bow, middle and stern in a curve at full speed, each on the port and starboard side: how deep the
## hull's lowest point (from [constant SIDE] m off the keel) lies below the drawn water.
static func measure_sides(test: Object, boat: Node3D, name: String) -> void:
	var stays := true
	for part: Array in [["Bug", 2.6], ["Mitte", 0.0], ["Heck", -2.8]]:
		var deep: Array[float] = []
		for side: float in [1.0, 0.0, -1.0]:
			var p := _lowest(boat, part[1], side)
			deep.append(_surface(test.call("_scene"), p) - p.y)
		print("BOOTE RUMPF %s %s links %.2f Kiel %.2f rechts %.2f m" % ([name, part[0]] + deep))
		stays = stays and (part[0] == "Bug" or deep.max() > 0.15)
	var tilt := boat.rotation_degrees
	var info := "Bug hoch %.1f, Schräglage %.1f Grad, %.1f m/s"
	test.call(
		"check", "Rumpf im Wasser, " + name, stays, info % [-tilt.x, tilt.z, boat.physics.ahead]
	)


## Lowest point (world) of the cut through the hull [param z] m ahead of the middle, on
## [param side] (1 port, -1 starboard, 0 = anywhere).
static func _lowest(boat: Node3D, z: float, side: float) -> Vector3:
	var best := Vector3(0.0, INF, z)
	for node: Node in boat.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if inst.mesh == null or not inst.is_visible_in_tree():
			continue
		var to_boat := boat.global_transform.affine_inverse() * inst.global_transform
		var tris := to_boat * inst.mesh.get_faces()
		for i: int in tris.size():
			var a := tris[i]
			var b := tris[i + 1 if i % 3 < 2 else i - 2]
			if (a.z - z) * (b.z - z) > 0.0 or is_equal_approx(a.z, b.z):
				continue
			var at := a.lerp(b, (z - a.z) / (b.z - a.z))
			if (side == 0.0 or at.x * side >= SIDE) and at.y < best.y:
				best = at
	return boat.global_transform * best


## The camera of picture [param name] must not be below the drawn ground.
static func camera_above(test: Object, name: String) -> void:
	var tiles: Node = (test.call("_scene") as Node).get_node_or_null(^"TerrainView")
	var cam: Camera3D = (test.call("_sv") as SubViewport).get_camera_3d()
	if tiles == null or cam == null:
		return
	var over := _surface(tiles, cam.global_position, 0)
	var free := is_nan(over) or over < cam.global_position.y
	test.call("check", "Kamera über dem Boden, " + name, free, "%.2f" % over)


## The boat must lie under the open sky: no ground drawn over it.
static func open_sky(test: Object, boat: Node3D) -> void:
	var tiles: Node = (test.call("_scene") as Node).get_node_or_null(^"TerrainView")
	var over := NAN if tiles == null else _surface(tiles, boat.global_position, 0)
	var free: bool = is_nan(over) or over < float(boat.get("surface")) + 0.05
	test.call("check", "Liegeplatz %d unter freiem Himmel" % boat.get("nr"), free, "%.2f" % over)


## Depth of the keel [param z] m ahead of the middle below the drawn surface; NAN without one.
static func _below(test: Object, boat: Node3D, z: float) -> float:
	var p: Vector3 = boat.global_transform * Vector3(0.0, 0.0, z)
	return _surface(test.call("_scene"), p) - p.y


## Height of the highest visible triangle of layer [param layer] (0 = any) over or under
## [param p].
static func _surface(scene: Node, p: Vector3, layer := LAYER) -> float:
	var top := NAN
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if layer != 0 and inst.layers != layer:
			continue
		if not inst.is_visible_in_tree() or inst.mesh == null:
			continue
		if str(inst.get_path()).contains(MIST):
			continue
		var at := inst.global_transform.affine_inverse() * p
		var tris := inst.mesh.get_faces()
		for i: int in range(0, tris.size(), 3):
			var y := _height(tris[i], tris[i + 1], tris[i + 2], at)
			y += inst.global_position.y
			if not is_nan(y) and (is_nan(top) or y > top):
				top = y
	return top


static func _height(a: Vector3, b: Vector3, c: Vector3, p: Vector3) -> float:
	var flat := func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
	var ab: Vector2 = flat.call(b - a)
	var ac: Vector2 = flat.call(c - a)
	var ap: Vector2 = flat.call(p - a)
	var area := ab.cross(ac)
	if absf(area) < 0.0001:
		return NAN
	var u := ap.cross(ac) / area
	var v := ab.cross(ap) / area
	if u < 0.0 or v < 0.0 or u + v > 1.0:
		return NAN
	return a.y + (b.y - a.y) * u + (c.y - a.y) * v
