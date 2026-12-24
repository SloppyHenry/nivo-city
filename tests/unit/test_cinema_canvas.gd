extends "res://tests/test_case.gd"
## The running film on the screens: its four corners form a flat, upright rectangle in the format
## of the screen and lie exactly on the still picture of the building model.

const SLOT := "vx_bild_leinwand_"
const HOUSES: Array[String] = ["freizeit/xxl_kino", "freizeit/autokino"]
## Accepted distance between a corner of the film and of the screen beside each other (m).
const NEAR := 0.005


func test_the_film_is_a_rectangle_in_the_format_of_the_screen() -> void:
	var halls := _halls()
	assert_eq(halls.size(), 6)
	for hall: CinemaPlaces.Hall in halls:
		var c := _corners(hall)
		var across := c[1] - c[0]
		var up := c[3] - c[0]
		assert_true(c[2].distance_to(c[0] + across + up) < 0.001, hall.id + ": parallelogram")
		assert_true(absf(across.normalized().dot(up.normalized())) < 0.001, hall.id + ": square")
		assert_true(absf(across.y) < 0.001 and absf(up.dot(hall.facing)) < 0.001, hall.id)
		assert_almost_eq(across.length() / up.length(), hall.size.x / hall.size.y, 0.001)
		for point: Vector3 in _points(hall):
			var depth := (point - hall.center).dot(hall.facing)
			assert_almost_eq(depth, CinemaCanvas.GAP, 0.001)


func test_the_film_lies_exactly_on_the_screen_of_the_model() -> void:
	for house: String in HOUSES:
		var scene := (load(BuildingAssets.path(house)) as PackedScene).instantiate()
		var screens := _screens(scene, Transform3D.IDENTITY)
		assert_true(not screens.is_empty(), house)
		for hall: CinemaPlaces.Hall in _halls():
			if hall.building.begins_with(house):
				_compare(hall, screens)
		scene.free()


## The screens of the model at [param hall] have their corners behind those of the film. A small
## copy of the picture elsewhere (sign at the street) shares the surface and does not count.
func _compare(hall: CinemaPlaces.Hall, screens: Array[PackedVector3Array]) -> void:
	var found := 0
	for all: PackedVector3Array in screens:
		var points := Array(all).filter(
			func(p: Vector3) -> bool:
				return p.distance_to(hall.center) < hall.size.length() / 2.0 + 0.5
		)
		if points.is_empty():
			continue
		found += 1
		for p: Vector3 in points:
			var depth := (p - hall.center).dot(hall.facing)
			assert_true(absf(depth) < NEAR, "%s: bent by %.3f m" % [hall.id, depth])
		for corner: Vector3 in _corners(hall):
			var on_wall := corner - hall.facing * CinemaCanvas.GAP
			var far := INF
			for p: Vector3 in points:
				far = minf(far, p.distance_to(on_wall))
			assert_true(far < NEAR, "%s: corner off by %.3f m" % [hall.id, far])
	assert_true(found > 0, hall.id + ": screen found in the model")


func _halls() -> Array[CinemaPlaces.Hall]:
	var list: Array[GlbPlacement] = []
	for house: String in HOUSES:
		var p := GlbPlacement.new()
		p.group = house.get_slice("/", 0)
		p.model = house.get_slice("/", 1)
		p.transform = Transform3D.IDENTITY
		list.append(p)
	var places := CinemaPlaces.new()
	places.scan(list)
	return places.halls


func _points(hall: CinemaPlaces.Hall) -> PackedVector3Array:
	return CinemaCanvas.build(hall).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## Corners of the film: bottom left, bottom right, top right, top left as the audience sees it.
func _corners(hall: CinemaPlaces.Hall) -> PackedVector3Array:
	var p := _points(hall)
	var last := p.size() - 1
	return PackedVector3Array([p[1], p[last], p[last - 1], p[0]])


## The points of all screens below [param node] in the model's space.
func _screens(node: Node, at: Transform3D) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var here := at * (node as Node3D).transform if node is Node3D else at
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := (node as MeshInstance3D).mesh
		for i: int in mesh.get_surface_count():
			var look := mesh.surface_get_material(i)
			if look != null and look.resource_name.begins_with(SLOT):
				out.append(
					here * (mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
				)
	for child: Node in node.get_children():
		out.append_array(_screens(child, here))
	return out
