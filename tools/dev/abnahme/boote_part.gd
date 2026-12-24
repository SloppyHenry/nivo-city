extends RefCounted
## Boats in wellen_test.gd (`boote`, editor test map): the smuggler boat on a fixed course,
## standing, slow, fast, in a curve and along the shore wall, each from above and at water level.

const PART: GDScript = preload("res://tools/dev/abnahme/wellen_part.gd")
const BAHN: GDScript = preload("res://tools/dev/abnahme/boote_bahn.gd")
const BOAT := "res://assets/models/fahrzeuge/boat_smuggler.glb"
const WALL := Vector2(-236.0, -350.0)
const BASIN := Vector2(212.0, 26.0)

## Course state of the boat: position (xz), heading (rad, 0 = +z), speed (m/s).
static var _at := Vector2.ZERO
static var _yaw := 0.0
static var _boat: Node3D
static var _vel := Vector3.ZERO
static var _lv := 0.0


## Reports the boat every frame, also while a picture is being taken (entries go stale in 0.5 s).
static func _report() -> void:
	if is_instance_valid(_boat):
		var hull: Vector3 = _boat.get_meta(WaveHull.META)
		WaterQuery.bodies.report(_boat, Vector3(_at.x, _lv, _at.y), _vel, hull.z, _lv)


static func boats(t: SceneTree) -> void:
	var boat := _make(t)
	_boat = boat
	t.process_frame.connect(_report)
	t.call(
		"check",
		"boote: Rumpf gemessen",
		boat.get_meta(WaveHull.META).x > 2.0,
		"%s" % boat.get_meta(WaveHull.META)
	)
	# Water is loaded around the player: the figure waits on the bank near each course.
	var m: Node = PART.modes(t)
	m.call("put", WALL + Vector2(3, 0), -PI / 2, 1)
	await t.call("frames", 60)
	# Along the shore wall: standing, slow, fast (left out with `kurve`: only the curve again).
	if not OS.get_cmdline_user_args().has("kurve"):
		await _straight(t, boat)
	# Curve in the harbour basin.
	m.call("put", BASIN + Vector2(0, 6), PI, 1)
	await t.call("frames", 60)
	var c: Dictionary = BAHN.call("find", BASIN, boat.get_meta(WaveHull.META))
	t.call("check", "boote: Kurve gefunden", not c.is_empty(), "%s" % c)
	if not c.is_empty():
		_at = c["start"]
		_yaw = c["yaw"]
		await _run(t, boat, BAHN.SPEED, c["secs"], c["turn"], "kurve")
	t.process_frame.disconnect(_report)
	t.call("field").set("focus_override", null)
	boat.queue_free()


## The glb under a node that carries the hull, forward along -Z of the node.
static func _make(t: SceneTree) -> Node3D:
	var root := Node3D.new()
	var model := (load(BOAT) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	t.call("sv").get_node("Scene3D").add_child(root)
	var box := AABB()
	for m: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		box = (
			box.merge(mi.global_transform * mi.get_aabb())
			if box.size != Vector3.ZERO
			else mi.global_transform * mi.get_aabb()
		)
	# Long side along -Z.
	if box.size.x > box.size.z:
		model.rotation.y = PI / 2
	var length := maxf(box.size.x, box.size.z)
	var beam := minf(box.size.x, box.size.z)
	root.set_meta(WaveHull.META, Vector3(length, beam, clampf(box.size.y * 0.3, 0.3, 1.2)))
	root.set_meta(&"draft_drop", box.position.y + box.size.y * 0.3)
	return root


## A wet start near [param p]: walks west, away from the wall, to water deep enough for a hull.
static func _lane(p: Vector2) -> Vector2:
	for i: int in 30:
		var q := p + Vector2(-i * 0.5, 0)
		var w := WaterQuery.at(Vector3(q.x, 0, q.y))
		if w.wet() and w.level - w.bed > 1.2:
			return q - Vector2(4.0, 0)
	return p


## Drives the boat [param secs] s at [param v] m/s, turning [param turn] rad/s, reporting it to
## the water; pictures from above and at water level at the end.
static func _straight(t: SceneTree, boat: Node3D) -> void:
	_at = _lane(WALL)
	_yaw = 0.0
	await _run(t, boat, 0.0, 3.0, 0.0, "stand")
	await _run(t, boat, 2.0, 5.0, 0.0, "langsam")
	_at = _lane(WALL) - Vector2(0, 30)
	await _run(t, boat, 9.0, 4.0, 0.0, "schnell")


static func _run(
	t: SceneTree, boat: Node3D, v: float, secs: float, turn: float, name: String
) -> void:
	var f: Node = t.call("field")
	# One field step per frame on a slow machine: the boat moves by a step, not a 60 Hz frame,
	# so its speed in the field's time is the one it reports.
	var dt := WaveField.STEP
	for i: int in int(secs / dt):
		_yaw += turn * dt
		var dir := Vector2(sin(_yaw), cos(_yaw))
		_at += dir * v * dt
		var w := WaterQuery.at(Vector3(_at.x, 0, _at.y))
		_lv = w.level if w.wet() else _lv
		var lv := _lv
		var bob := WaveHull.rock(i * dt, 7) if v < 0.25 else Vector2.ZERO
		# Map water is drawn TerrainMesh.SINK below its level, the city water at its own (as
		# the drivable boats do).
		var city := is_equal_approx(lv, WorldGround.Y_WATER)
		var drawn := lv if city else lv - TerrainMesh.SINK
		boat.position = Vector3(_at.x, drawn - float(boat.get_meta(&"draft_drop")), _at.y)
		boat.rotation = Vector3(bob.x, atan2(-dir.x, -dir.y), bob.y)
		_vel = Vector3(dir.x, 0, dir.y) * v
		f.set("focus_override", _at)
		var side := Vector3(-dir.y, 0, dir.x)
		var p := Vector3(_at.x, lv, _at.y)
		await PART.look(t, p + side * 9.0 - Vector3(dir.x, 0, dir.y) * 6.0 + Vector3(0, 7, 0), p)
	t.call(
		"check",
		"boote %s: im Wasser" % name,
		WaterQuery.at(Vector3(_at.x, 0, _at.y)).wet(),
		"%s" % _at
	)
	await t.call("shot", "boot_%s_oben" % name, true)
	var p2 := boat.position
	var fwd := Vector3(sin(_yaw), 0, cos(_yaw))
	var side2 := Vector3(-fwd.z, 0, fwd.x)
	var eye := p2 + side2 * 7.0 - fwd * 9.0
	eye.y = WaterQuery.at(p2).level + 0.6
	await PART.look(t, eye, p2 + fwd * 3.0, 2)
	await t.call("shot", "boot_%s_flach" % name, false)
	# At an angle from the front, onto the bow.
	var bow := p2 + fwd * 3.0
	bow.y = WaterQuery.at(p2).level
	await PART.look(t, bow + fwd * 6.0 + side2 * 4.0 + Vector3(0, 3.0, 0), bow, 2)
	await t.call("shot", "boot_%s_vorn" % name, false)


## Without a picture (`bahn`): the water map around the basin and the curve that fits.
static func scout(t: SceneTree) -> void:
	var m: Node = PART.modes(t)
	m.call("put", BASIN + Vector2(0, 6), PI, 1)
	await t.call("frames", 60)
	var hull := Vector3(8.4, 3.15, 0.735)
	print("WELLEN KARTE um %s:\n%s" % [BASIN, BAHN.call("map", BASIN)])
	var c: Dictionary = BAHN.call("find", BASIN, hull)
	t.call("check", "bahn: Kurve auf tiefem Wasser", not c.is_empty(), "%s" % c)
