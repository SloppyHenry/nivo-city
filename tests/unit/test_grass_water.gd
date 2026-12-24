extends "res://tests/test_case.gd"
## No grass in the water, but up to it on the bank ([GrassField], [WaterQuery]): the city river
## of Neontal and an editor map with shore wall, river bank, harbour basin and lake.

const Karte := preload("res://tools/dev/abnahme/wasserbau_map.gd")
const STEP := 0.3

var _streets: StreetBuilder
var _grass: GrassField


func before_each() -> void:
	_streets = StreetBuilder.new()
	_grass = GrassField.new()
	_grass.road = RoadHeight.new()
	_grass.road.use_streets(_streets)


func after_each() -> void:
	_grass.free()
	_streets.free()
	WaterQuery.reset()


## Patches every [constant STEP] m in [param area], settled as in the game.
func _settle(area: Rect2) -> PackedFloat32Array:
	var rows := PackedFloat32Array()
	for iz: int in ceili(area.size.y / STEP):
		for ix: int in ceili(area.size.x / STEP):
			var p := area.position + Vector2(ix, iz) * STEP
			rows.append_array([1.0, 0.0, 0.0, p.x, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0, 1.0, p.y])
	return _grass._settled(rows, WaterQuery.has_water())


## Blades of [param rows] standing in the water; every blade foot counts, not only the middle.
func _wet(rows: PackedFloat32Array) -> int:
	var n := 0
	for i: int in range(0, rows.size(), GrassField.ROW):
		for turn: int in 8:
			var foot := Vector2.from_angle(turn * TAU / 8.0) * LawnMesh.REACH
			var s := WaterQuery.at(Vector2(rows[i + 3], rows[i + 11]) + foot)
			n += int(s.wet() and rows[i + GrassField.Y_AT] < s.level + 0.02 and s.depth > 0.05)
	return n


## Range of x of the patches in [param rows].
func _span(rows: PackedFloat32Array) -> Vector2:
	var out := Vector2(INF, -INF)
	for i: int in range(0, rows.size(), GrassField.ROW):
		out = Vector2(minf(out.x, rows[i + 3]), maxf(out.y, rows[i + 3]))
	return out


func test_editor_map_grass_ends_at_the_water() -> void:
	if not WaterQuery.available():
		return
	var f: HeightField = Karte.field(Rect2(-500, -500, 1000, 1200))
	_streets.ground = f
	WaterQuery.follow(f)
	# Shore wall at x = -236, water in the west of it: grass behind it, on the raised land.
	var wall := _settle(Rect2(-250, -352, 24, 4))
	assert_eq(_wet(wall), 0, "Mauer: kein Halm im Wasser")
	assert_true(_span(wall).x > -236.0, "Mauer: Gras ab %.1f" % _span(wall).x)
	assert_true(_span(wall).x < -234.5, "Mauer: Gras bis an die Kante, ab %.1f" % _span(wall).x)
	for i: int in range(0, wall.size(), GrassField.ROW):
		assert_true(wall[i + GrassField.Y_AT] > 1.5, "auf dem Land hinter der Mauer")
	# River without a wall: the edge of the water lies at x = -237.
	var bank := _settle(Rect2(-250, -200, 24, 4))
	assert_eq(_wet(bank), 0, "Ufer: kein Halm im Wasser")
	assert_true(_span(bank).x < -235.5, "Ufer: Gras ab %.1f" % _span(bank).x)
	for area: Rect2 in [Rect2(190, -30, 40, 60), Rect2(88, -70, 24, 20)]:
		var rows := _settle(area)
		assert_eq(_wet(rows), 0, "Becken und See: kein Halm im Wasser %s" % area)
		assert_true(rows.size() > 100 * GrassField.ROW, "Gras am Land bleibt %s" % area)


func test_neontal_grass_stays_out_of_the_river() -> void:
	if not WaterQuery.available():
		return
	var data := WorldGround.load_map(WorldGround.MAP)
	WaterQuery.use_city(data, WorldGround.MIN_RIVER)
	var kept := 0
	for r: Dictionary in data["rivers"]:
		var pts: Array = r["points"]
		for i: int in range(0, pts.size(), maxi(1, pts.size() / 6)):
			var half := maxf(float(r["width"]), WorldGround.MIN_RIVER) * 0.5
			var at := Vector2(float(pts[i][0]), float(pts[i][1]))
			var rows := _settle(
				Rect2(at - Vector2(half + 6.0, 1.0), Vector2(half * 2.0 + 12.0, 2.0))
			)
			assert_eq(_wet(rows), 0, "Fluss bei %s" % at)
			kept += rows.size() / GrassField.ROW
	assert_true(kept > 100, "am Ufer wächst Gras: %d" % kept)


func test_no_grass_in_the_rooms_of_a_house() -> void:
	var rows := _settle(Rect2(-6.0, -6.0, 12.0, 12.0))
	var home := Transform3D(Basis(Vector3.UP, 0.6), Vector3(1.0, -0.19, 0.5))
	var box := AABB(Vector3(-2.0, 0.0, -1.5), Vector3(4.0, 3.0, 3.0))
	var left := GrassField.outside(rows, home.affine_inverse(), box)
	assert_true(left.size() > 0 and left.size() < rows.size(), "some stays, some goes")
	for i: int in range(0, left.size(), GrassField.ROW):
		var at := home.affine_inverse() * Vector3(left[i + 3], left[i + 7], left[i + 11])
		assert_false(box.grow(0.5).has_point(at), "grass in the house at %s" % at)
