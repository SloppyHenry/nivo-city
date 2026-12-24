extends "res://tests/test_case.gd"
## The hole in the water surface lies inside the real hull and points to its bow: the boat one
## drives ([BoatNode], bow at +z) and the party ship (bow at -z like all models). Of many hulls
## the own boat and the nearest get a place in the wave field.

const STEP := 0.125
const SLICE := 0.25


func after_each() -> void:
	WaterQuery.bodies.clear()


## Half width of everything visible below [param root] per slice along z where it crosses the
## height [param line] (frame of [param root], which stands at [param xf]).
static func _widths(root: Node3D, xf: Transform3D, line: float) -> Dictionary:
	var out := {}
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		if inst.mesh == null or str(inst.name).ends_with("_fern"):
			continue
		var tris := xf.affine_inverse() * inst.global_transform * inst.mesh.get_faces()
		for i: int in tris.size():
			var a := tris[i]
			var b := tris[i + 1 if i % 3 < 2 else i - 2]
			if (a.y - line) * (b.y - line) >= 0.0:
				continue
			var p := a.lerp(b, (line - a.y) / (b.y - a.y))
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
	assert_eq(outside, 0, "%s: no hole beside the hull (of %d)" % [name, points])
	assert_true(ends.x < ends.y * 0.5, "%s: pointed at the bow %s" % [name, ends])


func test_driven_boat_standing_and_moving() -> void:
	var boat := BoatNode.new()
	Engine.get_main_loop().root.add_child(boat)
	boat.setup(0, null)
	boat.place(Vector2(3.0, 4.0), 0.7)
	boat.rotation = Vector3(0.0, 0.7, 0.0)
	var hull := WaveHull.of(boat)
	assert_eq(hull, BoatPhysics.HULL, "length, width, draught")
	var ahead := Vector2(sin(0.7), cos(0.7))
	assert_almost_eq(WaveHull.heading(boat, Vector3.ZERO).dot(ahead), 1.0, 0.001, "standing")
	var widths := _widths(boat, boat.global_transform, hull.z)
	for turn: float in [0.0, 0.5]:
		var v := ahead.rotated(turn) * 12.0
		var dir := WaveHull.heading(boat, Vector3(v.x, 0.0, v.y))
		assert_almost_eq(dir.dot(v.normalized()), 1.0, 0.001, "moving")
		var face := WaveHull.facing(boat, dir)
		assert_almost_eq(face.dot(ahead), 1.0, 0.001, "faces ahead")
		_check("boat %.1f" % turn, hull, face, boat.global_transform, widths, 1.0)
	boat.free()


func test_party_ship_floats_in_the_wave_field() -> void:
	var view := PartyShipView.new()
	Engine.get_main_loop().root.add_child(view)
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
	var xf := (e.body as Node3D).global_transform
	model.global_transform = at
	var face := WaveHull.facing(e.body, Vector2.ZERO)
	_check("party ship", hull, face, xf, _widths(model, xf, 0.0), -1.0)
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
