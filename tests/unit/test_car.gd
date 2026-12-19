extends "res://tests/test_case.gd"
## Tests rund um car (zusammengelegt aus 2 Dateien).

# --- car_height ----------------------------------------------------
# Cars stand on the drawn roadway: at most 5 cm below, 15 cm above –
# on all lanes of the shipped map, on a slope, on the bridge and while driving.

const SUNK := -0.05
const HOVER := 0.15
const STEP := 6.0
const WHEELS: Array[Vector3] = [
	Vector3(0.8, 0, 1.3), Vector3(-0.8, 0, 1.3), Vector3(0.8, 0, -1.3), Vector3(-0.8, 0, -1.3)
]
## Allowed share of wheels above [constant HOVER]: curb corners when turning, where a
## rigid car can't put down all wheels.
const STEP_SHARE := 0.001


func test_all_lanes_of_shipped_map() -> void:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(StreetBuilder.PLAN, ground)
	var surf := StreetMeshCache.load_or_build(plan, StreetBuilder.PLAN, ground)
	var drawn := {"Asphalt": surf["asphalt"], "Gehweg": surf["sidewalk"]}
	drawn["Kantstein"] = surf["curb"]
	drawn["Pflaster"] = StreetPlazas.build(surf["graph"], plan).paved
	_check_lanes(surf["graph"], plan, drawn, "Neontal")


func test_hill_and_bridge() -> void:
	var plan := _hill_plan()
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var deck := StreetMesher.Surface.new()
	BridgeDecks.add_all(plan, GroundHeight.new(), meshes.asphalt, deck, StreetMesher.Surface.new())
	var drawn := {"Asphalt": meshes.asphalt, "Gehweg": meshes.sidewalk}
	drawn["Kantstein"] = meshes.curb
	_check_lanes(graph, plan, drawn, "Hügel")
	var road := RoadHeight.new()
	road.use_surfaces(drawn)
	var top := road.height_at(250.0, 0.0, 8.0)
	assert_almost_eq(top, 8.0 + StreetMesher.Y_OFFSET + 0.02, 0.01, "Brückendeck: %.2f" % top)
	assert_almost_eq(road.height_at(0.0, 100.0, 12.0), 12.05, 0.1, "Straße auf dem Hügel")


func test_player_car_follows_road_while_driving() -> void:
	var plan := _hill_plan()
	var meshes := StreetMesher.build(StreetGraph.build(plan), plan)
	var car := PlayerCar.new()
	car.road = RoadHeight.new()
	car.road.use_surfaces({"Asphalt": meshes.asphalt})
	car.physics.place(Vector2(-190.0, 2.0), PI / 2.0)
	car.apply_pose(INF)
	var bad := 0
	var top := 0.0
	for k: int in 900:
		car.physics.place(Vector2(-190.0 + k * 0.4, 2.0), PI / 2.0)
		car.apply_pose()
		top = maxf(top, car.position.y)
		for w: Vector3 in WHEELS:
			var q := car.transform * w
			var gap := q.y - _brute(meshes.asphalt, q)
			bad += int(gap < SUNK or gap > HOVER)
	assert_eq(bad, 0, "Räder neben der Fahrbahnhöhe")
	assert_true(top > 11.0, "Auto fährt den Hügel hinauf: %.1f" % top)
	car.free()


## Street over a 12 m high hill, a cross street on top and a bridge at 8 m height.
static func _hill_plan() -> StreetPlanData:
	var plan := StreetPlanData.new()
	var main: Array[Vector3] = []
	for k: int in 21:
		var x := -200.0 + k * 20.0
		main.append(Vector3(x, 12.0 * maxf(0.0, cos(clampf(x / 160.0, -1.0, 1.0) * PI / 2.0)), 0.0))
	var side: Array[Vector3] = [Vector3(0, 12, 0), Vector3(0, 12, 120)]
	for pts: Array[Vector3] in [main, side]:
		var r := StreetPlanData.Poly.new()
		r.cls = StreetGraph.Class.COLLECTOR
		r.name = "T"
		r.points = pts
		plan.roads.append(r)
	var bridge := StreetPlanData.Poly.new()
	bridge.points = [Vector3(250, 8, -60), Vector3(250, 8, 60)]
	plan.bridges = [bridge]
	return plan


## Every lane and every turn path: place like [Vehicle], check against all triangles.
func _check_lanes(
	graph: StreetGraph, plan: StreetPlanData, drawn: Dictionary, what: String
) -> void:
	var road := RoadHeight.new()
	road.use_surfaces(drawn)
	var grid := _grid(drawn)
	var net := LaneNet.build(graph, plan, null)
	var sunk := 0
	var high := 0
	var wheels := 0
	for i: int in net.pieces.size():
		var s := 0.0
		while s < net.pieces[i].length:
			var p := net.point_at(i, s)
			var h := net.heading_at(i, s)
			var yaw := atan2(h.x, h.y)
			var at := Vector2(p.x, p.z)
			var pose := CarPose.solve(road, at, yaw, p.y, p.y + StreetMesher.Y_OFFSET)
			var basis := Basis.from_euler(Vector3(pose.y, yaw, pose.z))
			var xf := Transform3D(basis, Vector3(p.x, pose.x, p.z))
			for w: Vector3 in WHEELS:
				var q := xf * w
				var key := Vector2i(floori(q.x / 8.0), floori(q.z / 8.0))
				var y := _brute_list(grid.get(key, []), q)
				if is_nan(y):
					continue
				wheels += 1
				sunk += int(q.y - y < SUNK)
				high += int(q.y - y > HOVER)
			s += STEP
	assert_true(wheels > 50, "%s: nur %d Räder geprüft" % [what, wheels])
	assert_eq(sunk, 0, "%s: Räder unter der Fahrbahn (von %d)" % [what, wheels])
	assert_true(high <= wheels * STEP_SHARE, "%s: %d von %d Rädern schweben" % [what, high, wheels])


## 8 m grid of all triangles, independent of [RoadHeight].
static func _grid(drawn: Dictionary) -> Dictionary:
	var out := {}
	for label: String in drawn:
		var surf: StreetMesher.Surface = drawn[label]
		for t: int in range(0, surf.indices.size(), 3):
			var tri: Array[Vector3] = []
			for k: int in 3:
				tri.append(surf.verts[surf.indices[t + k]])
			var box := Rect2(Vector2(tri[0].x, tri[0].z), Vector2.ZERO)
			box = box.expand(Vector2(tri[1].x, tri[1].z)).expand(Vector2(tri[2].x, tri[2].z))
			for x: int in range(floori(box.position.x / 8.0), floori(box.end.x / 8.0) + 1):
				for z: int in range(floori(box.position.y / 8.0), floori(box.end.y / 8.0) + 1):
					if not out.has(Vector2i(x, z)):
						out[Vector2i(x, z)] = []
					out[Vector2i(x, z)].append(tri)
	return out


static func _brute(surf: StreetMesher.Surface, q: Vector3) -> float:
	var list: Array = []
	for t: int in range(0, surf.indices.size(), 3):
		var i := surf.indices
		list.append([surf.verts[i[t]], surf.verts[i[t + 1]], surf.verts[i[t + 2]]])
	return _brute_list(list, q)


## Top surface near the wheel (ray from above); NAN without a surface.
static func _brute_list(list: Array, q: Vector3) -> float:
	var best := NAN
	var from := q + Vector3.UP * 1.2
	for t: Array in list:
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, t[0], t[1], t[2])
		if hit == null:
			hit = Geometry3D.ray_intersects_triangle(from, Vector3.DOWN, t[0], t[2], t[1])
		if hit == null:
			continue
		var y := (hit as Vector3).y
		if y > q.y - 2.5 and not y <= best:
			best = y
	return best


# --- car_impact ----------------------------------------------------
# Display side of crashes: K.O. screen, dents on AI cars, wire flag for guests.


func test_ko_screen_shows_one_big_ko() -> void:
	var img := CitizenKo.image()
	var rows := {}
	for y: int in img.get_height():
		for x: int in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(NeonPalette.NEON_PINK):
				rows[y] = true
	assert_true(rows.size() >= img.get_height() - 2, "the letters fill the screen height")


func test_body_lies_down_and_gets_up() -> void:
	var body := CitizenBody.new()
	body.setup(CitizenProfileGenerator.generate(RandomNumberGenerator.new()))
	CitizenKo.show_on(body, 1.0, true)
	assert_true(is_equal_approx(body.rotation.x, -PI * 0.5), "flat on the back")
	assert_true(body.find_child(CitizenKo.NODE_NAME, true, false) != null, "screen attached")
	CitizenKo.show_on(body, 0.0, false)
	assert_true(is_zero_approx(body.rotation.x), "upright again")
	body.free()


func test_vehicle_takes_damage_values() -> void:
	var v := Vehicle.new()
	v.show_damage(PackedFloat32Array([0.5, 0, 2, 0.3, 0, 0, 0, 0, 0, 0]), 0)
	assert_true(is_equal_approx(v.damage, 0.5), "damage stored")
	v.free()


func test_knocked_out_flag_is_no_other_pose() -> void:
	var others := [
		TrafficCodec.INSIDE,
		TrafficCodec.SIT,
		TrafficCodec.BEND,
		TrafficCodec.TALK,
		TrafficCodec.EAT,
		TrafficCodec.LOOK
	]
	assert_true(not others.has(TrafficCodec.KNOCKED_OUT), "own code")
	# The looking pose (window, poster, phone) has its own code in the pose bits too.
	var mask := TrafficCodec.POSE_MASK | TrafficCodec.GESTURE
	assert_eq(TrafficCodec.LOOK & mask, TrafficCodec.LOOK, "fits the pose bits")
	assert_eq(others.count(TrafficCodec.LOOK), 1, "LOOK unique")
