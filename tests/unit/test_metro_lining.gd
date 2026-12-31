extends "res://tests/test_case.gd"
## The pavement joins the stairs of the subway without a gap, at every entrance of the maps that
## come with the game and on a slope.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")
## Height of the top step below the street, as in the model of the stairs (m).
const TOP_STEP := -0.167


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	MetroLayout.forget()
	GroundOpenings.use(null)


## Checks all entrances of the active map; returns how many there are.
func _check_map(map_name: String) -> int:
	var streets := ServerStreets.create(MapSource.LEGACY_PLAN, true)
	var road := RoadHeight.new()
	road.use_surfaces(streets.surfaces, streets.ground)
	var layout := MetroLayout.active()
	var seen := 0
	for h: MetroLayout.Hall in layout.halls:
		var station := MetroStation.create(h, layout, NeonPalette.NEON_CYAN)
		station.settle(road)
		for mouth: MetroMouth in station.mouths.find_children("*", "MetroMouth", false, false):
			seen += 1
			var text := "%s %s %s" % [map_name, h.name, mouth.position]
			_check_mouth(
				station.transform * mouth.transform * mouth.lining.transform, mouth, road, text
			)
		station.free()
	return seen


## Looks from the stairs at the edge of the pavement on all four sides: between stairs and
## pavement there is always the wall, and it does not stand out above the pavement.
func _check_mouth(xf: Transform3D, mouth: MetroMouth, road: RoadHeight, text: String) -> void:
	assert_true(mouth.lining.mesh != null, text + ": no wall")
	if mouth.lining.mesh == null:
		return
	var faces := mouth.lining.mesh.get_faces()
	var half := MetroLayout.OPENING * 0.5 + Vector2(GroundOpenings.MARGIN, 0.0)
	var open := 0
	var where := ""
	var above := 0.0
	for side: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		for k: int in 9:
			var along := (k / 4.0 - 1.0) * 0.99
			var edge := side * half + Vector2(side.y, side.x) * along * half
			var out := xf * Vector3(edge.x + side.x * 0.05, 0.0, edge.y + side.y * 0.05)
			var y := road.height_at(out.x, out.z, xf.origin.y)
			if is_nan(y):
				continue
			var top := y - xf.origin.y
			for level: float in [TOP_STEP, 0.0, 0.5 * (TOP_STEP + top), top - 0.02]:
				if level < top - 0.01:
					if not _covered(faces, edge, side, level):
						open += 1
						where = "at %s, %.2f m up" % [edge, level]
			if side.y < 0.0:
				above = maxf(above, _top(faces, edge) - top)
	assert_eq(open, 0, text + ": gaps below the pavement " + where)
	assert_true(above < 0.03, text + ": %.3f m above the pavement" % above)


func _covered(faces: PackedVector3Array, edge: Vector2, side: Vector2, y: float) -> bool:
	var from := Vector3(edge.x - side.x * 0.3, y, edge.y - side.y * 0.3)
	var way := Vector3(side.x, 0.0, side.y)
	for i: int in range(0, faces.size(), 3):
		if (
			Geometry3D.ray_intersects_triangle(from, way, faces[i], faces[i + 1], faces[i + 2])
			!= null
		):
			return true
	return false


## Upper end of the front wall at [param edge].
func _top(faces: PackedVector3Array, edge: Vector2) -> float:
	for step: int in 200:
		var y := 1.0 - step * 0.01
		if _covered(faces, edge, Vector2(0, -1), y):
			return y
	return -INF


func test_pavement_joins_every_entrance_of_the_bundled_map() -> void:
	MapSource.reset()
	GroundOpenings.use(MapSource.map_for(MapSource.LEGACY_PLAN))
	assert_true(_check_map("Neontal") > 10, "entrances of the map")


func test_pavement_joins_every_entrance_of_the_test_map() -> void:
	assert_false(Maps.use().is_empty(), "; ".join(MapStore.last_errors))
	assert_eq(_check_map("Probe"), 10)


## A pavement that climbs beside the stairs, across and along, and one that falls away.
func test_the_wall_follows_a_slope() -> void:
	for slope: Vector2 in [Vector2(0.1, 0.0), Vector2(0.0, 0.1), Vector2(-0.06, -0.1)]:
		var pavement := func(x: float, z: float) -> float: return 0.13 + x * slope.x + z * slope.y
		var lining := MetroLining.new()
		lining.fit(Transform3D.IDENTITY, pavement)
		var faces := lining.mesh.get_faces()
		for k: int in 9:
			var edge := Vector2((k / 4.0 - 1.0) * 1.2, -3.75)
			var top: float = pavement.call(edge.x, edge.y - MetroLining.OUTSIDE)
			assert_almost_eq(_top(faces, edge), top, 0.021, "slope %s at %.1f" % [slope, edge.x])
		lining.free()
