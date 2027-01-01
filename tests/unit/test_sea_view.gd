extends "res://tests/test_case.gd"
## The sea of a map ([SeaView]): the real water surface lies over every wet cell, the ground
## plate and the meadows never cover it, it goes on outside the map, and a dry map has none.

const EDGE := 100.0


func after_each() -> void:
	WaterQuery.reset()
	GroundCut.current = {}


## 384 x 384 m: painted sea west of x = 100, land at 1.5 m east of it.
func _field(sea := true) -> HeightField:
	var f := HeightField.create(Rect2(-64, -64, 384, 384))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var wet := sea and f.center_of(ix, iz).x < EDGE
			f.heights[f.idx(ix, iz)] = -3.0 if wet else 1.5
			f.water[f.idx(ix, iz)] = 1 if wet else 0
	return f


func _view(f: HeightField) -> SeaView:
	var v := SeaView.new()
	for t: Vector2i in f.tiles_in(f.area()):
		v.set_tile(f, t)
	return v


func _mask(f: HeightField) -> Dictionary:
	var cut := GroundCut.new()
	for t: Vector2i in f.tiles_in(f.area()):
		cut.set_tile(t, TerrainTileMesher.build(f, t, TerrainView.FINE_SUB, f)[4])
	return cut.mask(f)


## Triangles of the surface in all tiles.
func _surface(v: SeaView) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c: Node in v.get_children():
		out.append_array(((c as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)[0])
	return out


static func _covers(tris: PackedVector3Array, p: Vector2) -> bool:
	for i: int in range(0, tris.size(), 3):
		var a := Vector2(tris[i].x, tris[i].z)
		var b := Vector2(tris[i + 1].x, tris[i + 1].z)
		var c := Vector2(tris[i + 2].x, tris[i + 2].z)
		if Geometry2D.point_is_inside_triangle(p, a, b, c):
			return true
	return false


func test_real_water_lies_over_every_wet_cell() -> void:
	var f := _field()
	var v := _view(f)
	var tris := _surface(v)
	var bare := 0
	var dry := 0
	for iz: int in f.rows:
		for ix: int in f.cols:
			var p := f.center_of(ix, iz) + Vector2(0.7, 0.3)
			var there := _covers(tris, p)
			if f.water[f.idx(ix, iz)] != 0:
				bare += 0 if there else 1
			elif p.x > EDGE + f.cell * 2.0:
				dry += 1 if there else 0
	assert_eq(bare, 0, "Zellen ohne Wasser")
	assert_eq(dry, 0, "Wasser über Land")
	assert_true(tris.size() / 3 < 400, "wenige Dreiecke: %d" % (tris.size() / 3))
	for c: Node in v.get_children():
		var mat := (c as MeshInstance3D).material_override as WaterMaterial
		assert_true(mat != null, "dasselbe Wasser wie Flüsse und Seen")
	v.free()


## Goes red when the plate, a meadow or the ground of the map lies over the water again.
func test_nothing_of_the_ground_covers_the_sea() -> void:
	var f := _field()
	var v := _view(f)
	var mask := _mask(f)
	var img := (mask["texture"] as ImageTexture).get_image()
	var covered := 0
	var wet := 0
	for iz: int in range(0, f.rows):
		for ix: int in range(0, f.cols):
			if f.water[f.idx(ix, iz)] == 0:
				continue
			wet += 1
			var p := f.center_of(ix, iz)
			var uv: Vector2 = (p - mask["origin"]) / mask["size"]
			var open := img.get_pixelv(Vector2i(uv * Vector2(img.get_size()))).r > 0.5
			covered += 0 if open or SeaView.Y > WorldGround.Y_LAND else 1
	assert_true(wet > 500 and covered == 0, "%d von %d Zellen verdeckt" % [covered, wet])
	for t: Vector2i in f.tiles_in(f.area()):
		for p: Vector3 in (
			TerrainTileMesher.build(f, t, TerrainView.FINE_SUB, f)[0] as PackedVector3Array
		):
			if p.x < EDGE - f.cell:
				assert_true(p.y < SeaView.Y, "Grund über dem Wasser bei %s" % p)
	v.free()


func test_sea_goes_on_outside_and_the_plate_opens_there() -> void:
	var f := _field()
	WaterQuery.use_field(f)
	var beyond := WaterQuery.sea_beyond(SeaView.REACH)
	assert_true(beyond.size() >= 3, "West, Nord und Süd: %s" % str(beyond))
	var out := SeaView.outside(beyond)
	assert_true(_covers(out, Vector2(-1000, 100)), "Westen")
	assert_true(_covers(out, Vector2(0, 2000)), "Süden")
	assert_false(_covers(out, Vector2(280, 2000)), "vor dem Land kein Meer")
	var g := WorldGround.new()
	g.build()
	g.cut_for_map(_mask(f))
	for n: String in ["Grund", "GrundLoch"]:
		var plate := g.find_child(n, true, false) as MeshInstance3D
		if plate == null:
			continue
		var tris := plate.mesh.get_faces()
		assert_false(_covers(tris, Vector2(-1000, 100)), "%s im Westen offen" % n)
		assert_false(_covers(tris, Vector2(0, 2000)), "%s im Süden offen" % n)
	g.free()


func test_a_dry_map_has_no_sea() -> void:
	var f := _field(false)
	var v := _view(f)
	assert_eq(v.get_child_count(), 0, "keine Fläche")
	WaterQuery.use_field(f)
	assert_true(WaterQuery.sea_beyond(SeaView.REACH).is_empty(), "nichts draußen")
	assert_false(_mask(f).has("sea"), "keine Meerzellen")
	v.free()


func test_filled_sea_disappears() -> void:
	var f := _field()
	var v := _view(f)
	var before := v.get_child_count()
	f.water.fill(0)
	f.heights.fill(1.5)
	WaterQuery.field_changed()
	for t: Vector2i in f.tiles_in(f.area()):
		v.set_tile(f, t)
	var left := 0
	for c: Node in v.get_children():
		left += 0 if c.is_queued_for_deletion() else 1
	assert_true(before > 0 and left == 0, "aufgeschüttet: %d Flächen übrig" % left)
	v.free()


## Brush, undo and loading go through [method TerrainView.refresh]: the sea follows at once.
func test_the_sea_follows_the_brush() -> void:
	var f := _field(false)
	var view := TerrainView.new()
	var sea := SeaView.new()
	(view.get("_sea") as Node).free()
	view.set("_sea", sea)
	view.field = f
	WaterQuery.use_field(f)
	assert_false(WaterQuery.at(Vector2(0, 0)).wet(), "erst Land")
	view.refresh_all()
	for iz: int in f.rows:
		for ix: int in f.cols:
			if f.center_of(ix, iz).x < EDGE:
				f.water[f.idx(ix, iz)] = 1
				f.heights[f.idx(ix, iz)] = -3.0
	view.refresh_all()
	view.settle()
	assert_true(sea.get_child_count() > 0, "Flächen da: %d" % sea.get_child_count())
	assert_false(is_nan(DrawnGround.height_at(97.3, 120.0)), "gezeichneter Grund")
	sea.free()
	view.free()
	assert_true(is_nan(DrawnGround.height_at(97.3, 120.0)), "geht mit der Ansicht")
