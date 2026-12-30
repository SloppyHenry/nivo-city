extends "res://tests/test_case.gd"
## The hole in the water surface lies inside the real hull and points to its bow: the boat one
## drives ([BoatNode], bow at +z) and the party ship (bow at -z like all models). Of many hulls
## the own boat and the nearest get a place in the wave field.

const STEP := 0.125
const SLICE := 0.25
## Height (m) of the cockpit floor over the keel.
const FLOOR := 0.5
## Half width (cm) of that floor up to the side walls.
const WALL := 96


func after_each() -> void:
	WaterQuery.bodies.clear()


## Half width of everything visible below [param root] per slice along z where it crosses the
## height [param line], both in the frame [param xf]. Tests run outside the scene tree.
static func _widths(root: Node3D, xf: Transform3D, line: float) -> Dictionary:
	var out := {}
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if inst.mesh == null or str(inst.name).ends_with("_fern"):
			continue
		var place := inst.transform
		var up := inst.get_parent() as Node3D
		while up != root:
			place = up.transform * place
			up = up.get_parent() as Node3D
		var tris := xf.affine_inverse() * root.transform * place * inst.mesh.get_faces()
		var cut: Array[Vector3] = []
		for i: int in tris.size():
			if i % 3 == 0:
				cut.clear()
			var a := tris[i]
			var b := tris[i + 1 if i % 3 < 2 else i - 2]
			if (a.y - line) * (b.y - line) >= 0.0:
				continue
			cut.append(a.lerp(b, (line - a.y) / (b.y - a.y)))
			if cut.size() < 2:
				continue
			# The whole cut through the triangle, not only its two ends.
			for step: int in 101:
				var p := cut[0].lerp(cut[1], step / 100.0)
				var k := floori(p.z / SLICE)
				out[k] = maxf(out.get(k, 0.0), absf(p.x))
	return out


## Half width at [param z]: between the nearest known slices, 0 beyond the ends.
static func _width_at(widths: Dictionary, z: float) -> float:
	var k := floori(z / SLICE)
	var before := k
	var after := k
	while before > k - 40 and not widths.has(before):
		before -= 1
	while after < k + 40 and not widths.has(after):
		after += 1
	return minf(widths.get(before, 0.0), widths.get(after, 0.0))


## Checks the hole of [param hull] (reported at [param at], facing [param face]) against
## [param widths] in the frame [param xf]; [param bow] = +1 if the bow lies at +z there.
func _check(
	name: String, hull: Vector3, face: Vector2, xf: Transform3D, widths: Dictionary, bow: float
) -> void:
	var ends := Vector2.ZERO  # widest hole near the bow and near the stern
	var outside := 0
	var points := 0
	var n := int(hull.x * 0.5 / STEP)
	for i: int in range(-n, n + 1):
		for j: int in range(-n, n + 1):
			var o := Vector2(i, j) * STEP
			if not WaveHull.cut_in(o, face, hull):
				continue
			points += 1
			var p := xf.basis.inverse() * Vector3(o.x, 0.0, o.y)
			outside += int(absf(p.x) > _width_at(widths, p.z))
			var along := p.z * bow / hull.x
			if along > 0.3:
				ends.x = maxf(ends.x, absf(p.x))
			elif along < -0.3:
				ends.y = maxf(ends.y, absf(p.x))
	assert_true(points > 100, "%s: the hole is there (%d)" % [name, points])
	if outside > 0:
		print("%s widths %s" % [name, widths])
	assert_eq(outside, 0, "%s: no hole beside the hull (of %d)" % [name, points])
	assert_true(ends.x < ends.y * 0.5, "%s: pointed at the bow %s" % [name, ends])


func test_driven_boat_heading_and_facing() -> void:
	var boat := BoatNode.new()
	boat.setup(0, null)
	boat.rotation = Vector3(0.0, 0.7, 0.0)
	assert_eq(WaveHull.of(boat), BoatPhysics.HULL, "length, width, draught")
	var ahead := Vector2(sin(0.7), cos(0.7))
	assert_almost_eq(WaveHull.heading(boat, Vector3.ZERO).dot(ahead), 1.0, 0.001, "standing")
	var v := ahead.rotated(0.5) * 12.0
	var dir := WaveHull.heading(boat, Vector3(v.x, 0.0, v.y))
	assert_almost_eq(dir.dot(v.normalized()), 1.0, 0.001, "moving")
	assert_almost_eq(WaveHull.facing(boat, dir).dot(ahead), 1.0, 0.001, "faces ahead")
	boat.free()


## Lying, rising before it planes, and at 13 m/s: the hole of the boat lies inside the hull where
## that cuts the water, and covers the floor wherever it is below the water.
func test_boats_hole_covers_the_wet_floor_and_nothing_beside_the_hull() -> void:
	var wet := 0
	for ahead: float in [0.0, 4.8, 8.0, 13.0]:
		var boat := BoatNode.new()
		boat.setup(0, null)
		boat.physics.place(Vector2.ZERO, 0.0)
		var look := _attitude(ahead)
		boat.transform = Transform3D(
			Basis.from_euler(Vector3(-look.y, 0.0, 0.0)),
			Vector3(0.0, look.x - BoatPhysics.HULL.z, 0.0)
		)
		WaterQuery.bodies.clear()
		WaterQuery.bodies.report(boat, boat.position, Vector3(0, 0, ahead), 0.45, 0.0)
		var hole := WaveHull.holes(WaterQuery.bodies.entries(), Vector2.ZERO)
		# 2 cm below the water: at rest its height is exactly a seam of the model, where no side
		# of the hull crosses it. Above the seam the hull only gets wider.
		var widths := _widths(boat, Transform3D.IDENTITY, -0.02)
		var outside := 0
		var points := 0
		for i: int in range(-16, 17):
			for j: int in range(-64, 65):
				var p := Vector2(i, j) / 16.0
				if WaveHull.in_hole(p, hole[0][0], hole[1][0]):
					points += 1
					outside += int(absf(p.x) > _width_at(widths, p.y))
		var name := "%.1f m/s" % ahead
		assert_true(points > 100, "%s: the hole is there (%d)" % [name, points])
		if outside > 0:
			print("%s widths %s" % [name, widths])
		assert_eq(outside, 0, "%s: no hole beside the hull" % name)
		for i: int in range(-WALL, WALL + 1):
			for j: int in range(-22, 17):
				var p := boat.transform * Vector3(i / 100.0, FLOOR, j / 10.0)
				if p.y < 0.0:
					wet += 1
					var dry := WaveHull.in_hole(Vector2(p.x, p.z), hole[0][0], hole[1][0])
					assert_true(dry, "%s: water on the floor at %s" % [name, p])
		boat.free()
	assert_true(wet > 0, "the floor does sink below the water at some speed")


## Leaning over in a curve the hole moves to the low side, where the water stands higher.
func test_leaning_boat_keeps_its_low_side_dry() -> void:
	for roll: float in [-0.12, 0.12]:
		var boat := BoatNode.new()
		boat.setup(0, null)
		var basis := Basis.from_euler(Vector3(-0.1, 0.0, roll))
		boat.transform = Transform3D(basis, Vector3(0.0, -0.35, 0.0))
		WaterQuery.bodies.clear()
		WaterQuery.bodies.report(boat, boat.position, Vector3(0, 0, 9), 0.45, 0.0)
		var hole := WaveHull.holes(WaterQuery.bodies.entries(), Vector2.ZERO)
		var low := -signf(roll)
		var wet := boat.transform * Vector3(low * 0.95, FLOOR, -2.0)
		assert_true(wet.y < 0.0, "the low side is under water")
		assert_true(WaveHull.in_hole(Vector2(low * 0.95, -2.0), hole[0][0], hole[1][0]), "dry")
		var beside := Vector2(-low * 0.92, -2.0)
		assert_false(WaveHull.in_hole(beside, hole[0][0], hole[1][0]), "raised side")
		boat.free()


## Rise and bow up (rad) at a steady [param ahead] m/s with full power ([BoatPhysics]).
static func _attitude(ahead: float) -> Vector2:
	var plane := smoothstep(5.0, 10.0, ahead)
	var hump := exp(-pow((ahead - 5.0) / 2.4, 2.0)) if ahead > 0.0 else 0.0
	return Vector2(0.16 * plane, 0.13 * hump + 0.095 * plane + (0.02 if ahead > 0.0 else 0.0))


## One picture takes longer than half a second: the boat still counts as in the water.
func test_slow_picture_does_not_drop_the_boat() -> void:
	var boat := Node3D.new()
	boat.set_meta(WaveHull.META, BoatPhysics.HULL)
	WaterQuery.bodies.report(boat, Vector3.ZERO, Vector3.ZERO, 0.45, 0.0)
	OS.delay_msec(700)
	assert_eq(WaterQuery.bodies.count(), 1)
	boat.free()
	assert_eq(WaterQuery.bodies.count(), 0, "a freed one is gone at once")


func test_party_ship_floats_in_the_wave_field() -> void:
	var view := PartyShipView.new()
	var at := Transform3D(Basis(Vector3.UP, 0.4), Vector3(10.0, -1.2, 20.0))
	view._float(at)
	view._physics_process(0.016)
	var entries := WaterQuery.bodies.entries()
	assert_eq(entries.size(), 1, "the ship reports itself")
	var e := entries[0]
	assert_almost_eq(e.level, -0.2, 0.001, "at water height")
	assert_almost_eq(e.immersion, PartyShip.WAVES.z, 0.001)
	var hull := WaveHull.of(e.body)
	assert_eq(hull, PartyShip.WAVES)
	var model := (load(BuildingAssets.path(PartyShip.MODEL)) as PackedScene).instantiate() as Node3D
	view.add_child(model)
	var xf := (e.body as Node3D).transform
	model.transform = at
	var face := WaveHull.facing(e.body, Vector2.ZERO)
	# A little above the water: at its very height lies a seam of the model.
	_check("party ship", hull, face, xf, _widths(model, xf, 0.1), -1.0)
	view.free()


func test_own_boat_and_the_nearest_get_the_places() -> void:
	var grid := WaveGrid.new(256, 40.0, 32)
	grid.place(Vector2.ZERO)
	var ships: Array[Node3D] = []
	for x: float in [14.0, -12.0, 9.0, 3.0, 6.0, -15.0]:
		var ship := Node3D.new()
		ship.set_meta(WaveHull.META, Vector3(8.0, 2.4, 0.5))
		ships.append(ship)
		WaterQuery.bodies.report(ship, Vector3(x, 0.0, 0.0), Vector3.ZERO, 0.5, 0.0)
	ships[5].set_meta(WaveHull.OWN_META, true)
	var sources := WaveSources.new()
	sources.gather(1.0 / 30.0, grid)
	var got: Array[float] = []
	for i: int in range(0, sources.hulls.size(), 2):
		got.append(sources.hulls[i].x)
	assert_eq(got, [-15.0, 3.0, 6.0, 9.0] as Array[float], "own first, then the nearest")
	for ship: Node3D in ships:
		ship.free()


func test_fleet_marks_the_own_boat() -> void:
	var fleet := BoatFleet.new()
	for nr: int in 2:
		var boat := BoatNode.new()
		boat.nr = nr
		fleet.boats.append(boat)
		fleet.add_child(boat)
	fleet.own = 1
	assert_eq(
		fleet.boats.map(func(b: BoatNode) -> bool: return b.get_meta(WaveHull.OWN_META)),
		[false, true]
	)
	fleet.own = -1
	assert_false(fleet.boats[1].get_meta(WaveHull.OWN_META))
	fleet.free()


## 13 m/s at 10 frames per second: the boat is drawn 1.3 m beyond its last report. The hole lies
## under the boat all the same, over the whole floor that can sink below the water.
func test_hole_keeps_up_with_a_fast_boat_and_slow_pictures() -> void:
	var boat := BoatNode.new()
	boat.setup(0, null)
	var yaw := 0.7
	var way := Vector3(sin(yaw), 0.0, cos(yaw))
	boat.rotation.y = yaw
	boat.position.y = -0.9  # the whole floor under water
	for i: int in 5:
		WaterQuery.bodies.report(boat, boat.position, way * 13.0, 0.45, -0.2)
		boat.position += way * 1.3
		var got := WaveHull.holes(WaterQuery.bodies.entries(), Vector2.ZERO)
		var hole: Vector4 = got[0][0]
		var bow: Vector4 = got[1][0]
		var middle := boat.position + way * (BoatNode.HOLE.x + BoatNode.HOLE.y) * 0.5
		var off := Vector2(hole.x, hole.y) - Vector2(middle.x, middle.z)
		assert_true(off.length() < 0.01, "hole under the boat as drawn: %s" % off)
		assert_almost_eq(Vector2(bow.x, bow.y).dot(Vector2(way.x, way.z)), 1.0, 0.001)
		assert_almost_eq(bow.z, -0.2, 0.001, "level")
		assert_eq(got[0][1], Vector4.ZERO, "no other hull")
		for z: float in [-2.2, -1.8, -1.4, -1.1]:
			for x: float in [-0.95, 0.0, 0.95]:
				var p: Vector3 = boat.transform * Vector3(x, 0.0, z)
				var dry := WaveHull.in_hole(Vector2(p.x, p.z), hole, bow)
				assert_true(dry, "dry at %.1f %.1f" % [x, z])
	boat.free()
