class_name ViewBuild
extends RefCounted
## Fills the [ViewsLayer] for one view from the map editor's state (terrain, plan,
## blocks): whole on switching on, only the changed cells where the view allows it.

## Cells per contour label tile (one height number per strong line and tile).
const LABEL_TILE := 24
## Texel edge of the quarter raster in m.
const QUARTER_CELL := 4.0


## Contours: water mask as raster (shore line), height numbers of all tiles.
static func contours(layer: ViewsLayer, f: HeightField) -> void:
	layer.set_colors(
		[NeonPalette.VIEW_CONTOUR, NeonPalette.VIEW_CONTOUR_MAJOR, NeonPalette.VIEW_WATERLINE]
	)
	water_mask(layer, f)
	layer.clear_labels()
	contour_labels(layer, f, Rect2i(0, 0, f.cols, f.rows))


static func water_mask(layer: ViewsLayer, f: HeightField) -> void:
	var wet := ViewRasters.wet(f)
	for i: int in wet.size():
		wet[i] *= 255
	layer.set_raster(Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_R8, wet), f.area())


## Height numbers of every label tile touching [param r].
static func contour_labels(layer: ViewsLayer, f: HeightField, r: Rect2i) -> void:
	var t0 := Vector2i(r.position.x / LABEL_TILE, r.position.y / LABEL_TILE)
	var t1 := Vector2i((r.end.x - 1) / LABEL_TILE, (r.end.y - 1) / LABEL_TILE)
	for tz: int in range(maxi(t0.y, 0), t1.y + 1):
		for tx: int in range(maxi(t0.x, 0), t1.x + 1):
			var cells := Rect2i(tx * LABEL_TILE, tz * LABEL_TILE, LABEL_TILE, LABEL_TILE)
			var raw := ViewRasters.labels(f, cells, LABEL_TILE)
			var items: Array = []
			for k: int in range(0, raw.size(), 4):
				var y := f.height_at(raw[k], raw[k + 1]) + 2.0
				items.append([Vector3(raw[k], y, raw[k + 1]), "%d m" % roundi(raw[k + 2])])
			layer.set_labels(Vector2i(tx, tz), items, NeonPalette.VIEW_CONTOUR_MAJOR)


## Slope: stage raster of the whole field.
static func slope(layer: ViewsLayer, f: HeightField) -> void:
	var st := ViewRasters.slope(f, Rect2i(0, 0, f.cols, f.rows))
	layer.set_raster(Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_R8, st), f.area())


## Slope stages of the cells in [param r] (grown by one: neighbors change their grade).
static func slope_patch(layer: ViewsLayer, f: HeightField, r: Rect2i) -> void:
	var g := r.grow(1).intersection(Rect2i(0, 0, f.cols, f.rows))
	if g.size.x <= 0 or g.size.y <= 0:
		return
	var st := ViewRasters.slope(f, g)
	layer.patch_raster(
		Image.create_from_data(g.size.x, g.size.y, false, Image.FORMAT_R8, st), g.position
	)


## Water flow of the whole field (the course below a change can move anywhere downhill).
static func flow(layer: ViewsLayer, f: HeightField) -> bool:
	return show_flow(layer, f, ViewRasters.flow(f, ViewRasters.wet(f)))


## Puts a finished flow raster ([FlowJob] or [method flow]) on the layer.
static func show_flow(layer: ViewsLayer, f: HeightField, data: PackedByteArray) -> bool:
	layer.set_colors([NeonPalette.VIEW_FLOW_LOW, NeonPalette.VIEW_FLOW_HIGH, NeonPalette.VIEW_SINK])
	if data.size() != f.cols * f.rows * 4:
		return false
	layer.set_raster(
		Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_RGBA8, data), f.area()
	)
	return true


## Quarters: plan areas, then the blocks with their painted or area quarter on top; names
## at the area centers and the painted points.
static func quarters(
	layer: ViewsLayer, map: MapData, blocks: Array, rect: Rect2, f: HeightField
) -> void:
	var names: Array[String] = []
	var polys: Array[PackedVector2Array] = []
	var ids := PackedInt32Array()
	var tags: Array = []
	for a: Dictionary in map.areas:
		var name := str(a.get("name", ""))
		var poly := MapGeometry.area_outline(a)
		if name.is_empty() or poly.size() < 3:
			continue
		_add(polys, ids, names, poly, name)
		tags.append([_center(poly), name])
	var districts: Array[Dictionary] = []
	districts.assign(map.districts)
	for b: BlockFinder.Block in blocks:
		var q := HouseBlocks.quarter_of(b, districts)
		if not q.is_empty():
			_add(polys, ids, names, b.polygon, q)
	for d: Dictionary in districts:
		tags.append([Vector2(float(d["x"]), float(d["z"])), str(d["name"])])
	var colors: Array[Color] = []
	for i: int in names.size():
		colors.append(ViewCatalog.quarter_color(i))
	layer.set_colors([NeonPalette.VIEW_NONE], colors)
	var data := ViewRasters.polygons(polys, ids, rect, QUARTER_CELL)
	var size := Vector2i(ceili(rect.size.x / QUARTER_CELL), ceili(rect.size.y / QUARTER_CELL))
	var used := Rect2(rect.position, Vector2(size) * QUARTER_CELL)
	layer.set_raster(Image.create_from_data(size.x, size.y, false, Image.FORMAT_R8, data), used)
	_tags(layer, tags, f)


static func _add(
	polys: Array[PackedVector2Array],
	ids: PackedInt32Array,
	names: Array[String],
	poly: PackedVector2Array,
	name: String
) -> void:
	var i := names.find(name)
	if i < 0:
		i = names.size()
		names.append(name)
	polys.append(poly)
	ids.append(i % 16)


static func _tags(layer: ViewsLayer, tags: Array, f: HeightField) -> void:
	var items: Array = []
	for t: Array in tags:
		var p: Vector2 = t[0]
		var y := 0.0 if f == null else f.height_at(p.x, p.y)
		items.append([Vector3(p.x, y + 6.0, p.y), t[1]])
	layer.set_labels(&"viertel", items, NeonPalette.UI_TEXT)


static func _center(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p: Vector2 in poly:
		c += p
	return c / float(maxi(poly.size(), 1))
