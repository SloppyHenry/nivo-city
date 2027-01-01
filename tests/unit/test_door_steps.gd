extends "res://tests/test_case.gd"
## The figures walk on the steps before the house doors: for every model with steps the walking
## height in front of each door matches the drawn model ([DoorSteps]).

const TOL_M := 0.03
## Half of this near an edge the grid may give the neighbour's height (m).
const EDGE := 0.05
## Sample points before a door: out to the street and to the side (m).
## Away from the edges of the 5 cm grid the steps are read on.
const OUT: Array[float] = [0.07, 0.17, 0.32]
const ASIDE: Array[float] = [-0.32, 0.01, 0.32]


func test_every_door_step_carries_the_walking_height() -> void:
	var checked := 0
	var on_step := 0
	for key: String in BuildingMeta.keys():
		if not BuildingMeta.stored(key).has(DoorSteps.META):
			continue
		var faces := DoorSteps.drawn_faces(key)
		DoorSteps.use([_placed(key, Transform3D.IDENTITY)] as Array[GlbPlacement])
		for e: Dictionary in BuildingAssets.entrances(key):
			var pos: Vector3 = e["pos"]
			var dir: Vector2 = e["dir"]
			var near := _around(faces, Vector2(pos.x, pos.z))
			for out: float in OUT:
				for aside: float in ASIDE:
					var at := Vector2(pos.x, pos.z) + dir * out + dir.orthogonal() * aside
					var drawn := _highest(near, at)
					if _at_an_edge(near, at, drawn):
						continue  # closer to the edge of a tread than its grid is fine
					var walked := DoorSteps.height_at(at.x, at.y, 0.0)
					checked += 1
					if is_nan(drawn):
						continue
					on_step += 1
					assert_almost_eq(walked, drawn, TOL_M, "%s at %s" % [key, at])
		BuildingAssets.clear_cache()
	assert_true(on_step > 100, "%d of %d points lie on a step" % [on_step, checked])


func test_the_figure_walks_up_the_step_of_a_placed_house() -> void:
	var key := "haeuser/stadthaus_laden_wohnen"
	var xf := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(100.0, 30.0, 50.0))
	DoorSteps.use([_placed(key, xf)] as Array[GlbPlacement])
	var road := RoadHeight.new()
	road.use_surfaces({}, GroundHeight.new())
	var door := BuildingAssets.entrances(key)[0]
	var pos: Vector3 = door["pos"]
	var front := xf * Vector3(pos.x, 0.0, pos.z - 0.1)
	assert_almost_eq(AvatarSwim.ground_at(front.x, front.z, 30.0, road), 30.25, TOL_M, "on it")
	DoorSteps.use([] as Array[GlbPlacement])
	assert_almost_eq(AvatarSwim.ground_at(front.x, front.z, 30.0, road), 0.0, TOL_M, "gone")


func test_feet_of_people_and_animals_come_from_the_figures_ground() -> void:
	var surfs := {}
	var walk := StreetMesher.Surface.new()
	walk.add_tri(Vector3(-10.0, 0.2, -10.0), Vector3(10.0, 0.2, -10.0), Vector3(10.0, 0.2, 10.0))
	walk.add_tri(Vector3(-10.0, 0.2, -10.0), Vector3(10.0, 0.2, 10.0), Vector3(-10.0, 0.2, 10.0))
	surfs["Gehweg"] = walk
	var road := RoadHeight.new()
	road.use_surfaces(surfs, GroundHeight.new())
	var before := FootSnap.road
	FootSnap.road = road
	var paws := FootSnap.new()
	var ground := AvatarSwim.ground_at(1.0, 1.0, 0.2, road)
	assert_almost_eq(paws.height(1.0, 1.0, 0.35), ground, TOL_M, "not floating")
	assert_almost_eq(paws.height(1.0, 1.0, 0.05), ground, TOL_M, "not sunk")
	assert_almost_eq(paws.height(1.0, 1.0, 5.0), 5.0, TOL_M, "another level")
	assert_true(FootSnap.on_ground(Vector3(1.0, 0.2, 1.0)), "outdoors")
	assert_false(FootSnap.on_ground(Vector3(1.0, 0.45, 1.0)), "on a floor above")
	FootSnap.road = before


static func _placed(key: String, xf: Transform3D) -> GlbPlacement:
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = xf
	return p


## The triangles within reach of a door at [param door].
static func _around(faces: PackedVector3Array, door: Vector2) -> PackedVector3Array:
	var area := Rect2(door, Vector2.ZERO).grow(1.0)
	var out := PackedVector3Array()
	for i: int in range(0, faces.size(), 3):
		var a := faces[i]
		var box := Rect2(a.x, a.z, 0.0, 0.0)
		box = box.expand(Vector2(faces[i + 1].x, faces[i + 1].z))
		box = box.expand(Vector2(faces[i + 2].x, faces[i + 2].z))
		# Treads are broad and level; goods set out before a shop are rounded and finely cut.
		var normal := (faces[i + 2] - a).cross(faces[i + 1] - a)
		var broad := maxf(box.size.x, box.size.y) >= 0.05
		var flat := absf(normal.normalized().y) >= 0.9
		if box.intersects(area, true) and broad and flat and minf(a.y, faces[i + 1].y) < 0.65:
			out.append_array([a, faces[i + 1], faces[i + 2]])
	return out


## Highest drawn point at [param at] below knee height; NAN if only the ground is there.
static func _highest(faces: PackedVector3Array, at: Vector2) -> float:
	var from := Vector3(at.x, 0.65, at.y)
	var best := NAN
	for i: int in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(
			from, Vector3.DOWN, faces[i], faces[i + 1], faces[i + 2]
		)
		if hit != null and (hit as Vector3).y > 0.03 and not (hit as Vector3).y <= best:
			best = (hit as Vector3).y
	return best


## Whether the drawn height changes within a grid cell of [param at].
static func _at_an_edge(faces: PackedVector3Array, at: Vector2, drawn: float) -> bool:
	for off: Vector2 in [
		Vector2(EDGE, 0.0), Vector2(-EDGE, 0.0), Vector2(0, EDGE), Vector2(0, -EDGE)
	]:
		var other := _highest(faces, at + off)
		if is_nan(other) != is_nan(drawn) or absf(other - drawn) > 0.02:
			return true
	return false
