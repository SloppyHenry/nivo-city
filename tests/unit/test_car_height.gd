extends "res://tests/test_case.gd"
## Autos stehen auf der gezeichneten Fahrbahn: höchstens 5 cm darunter, 15 cm darüber –
## auf allen Spuren der ausgelieferten Karte, am Hang, auf der Brücke und beim Fahren.

const SUNK := -0.05
const HOVER := 0.15
const STEP := 6.0
const WHEELS: Array[Vector3] = [
	Vector3(0.8, 0, 1.3), Vector3(-0.8, 0, 1.3), Vector3(0.8, 0, -1.3), Vector3(-0.8, 0, -1.3)
]
## Zulässiger Anteil an Rädern über [constant HOVER]: Kantsteinecken beim Abbiegen, wo ein
## starres Auto nicht alle Räder aufsetzen kann.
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


## Straße über einen 12 m hohen Hügel, Querstraße oben und eine Brücke in 8 m Höhe.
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


## Jede Spur und jeder Abbiegeweg: Aufstellen wie [Vehicle], Prüfen an allen Dreiecken.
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


## 8-m-Raster aller Dreiecke, unabhängig von [RoadHeight].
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


## Oberste Fläche nahe dem Rad (Strahl von oben); NAN ohne Fläche.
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
