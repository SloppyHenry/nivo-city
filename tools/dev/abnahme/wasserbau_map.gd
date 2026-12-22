class_name WasserbauMap
extends RefCounted
## Test map of the water structure pictures: 1 km of flat land at 2 m, a lake (level 0.8 m,
## shallow shore) in the east, a river along x = -250 that runs through a valley in the north. Built on
## it with the native kernels: a harbour basin on the lake, a shore wall with a 15° kink on the
## river, a dam with road across the valley. Saved below [member MapLibrary.root].

const GROUND := 2.0
const RIVER_X := -250.0
const RIVER_LEVEL := 0.5
const LAKE_LEVEL := 0.8
## Lake rectangle (x0, z0, x1, z1).
const LAKE := Rect2(100.0, -260.0, 320.0, 240.0)
## Valley of the dam (north of this z the river runs between hills).
const VALLEY_Z := 200.0
const DAM_Z := 420.0
## Slope of the valley floor upstream of the dam.
const RISE := 0.08


## Creates and saves the map; returns its folder. Empty without the native library.
static func create() -> String:
	var m := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Wasserbau")
	m.terrain = TerrainCodec.encode(field(m.bounds.grow(MapTemplates.MARGIN)))
	var id := MapLibrary.save_as(m, "Wasserbau")
	return MapLibrary.user_dir(id)


## The terrain with all waters and structures on [param area].
static func field(area: Rect2) -> HeightField:
	var f := HeightField.create(area)
	var lake := PackedInt32Array()
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			f.heights[f.idx(ix, iz)] = _height(c)
			if LAKE.has_point(c):
				lake.append(f.idx(ix, iz))
	f.waters.add_lake(f, LAKE.get_center(), LAKE_LEVEL, lake)
	# Flows south: from the head of the valley (rising floor) past the dam into the plain.
	var r := PackedFloat32Array()
	for z: float in [700.0, 560.0, DAM_Z, 350.0, 0.0, -350.0, -700.0]:
		r.append_array(PackedFloat32Array([RIVER_X, z, 26.0, 2.5, RIVER_LEVEL + _rise(z)]))
	f.waters.add_river(r)
	for w: Dictionary in works(f):
		f.waters.works.add(w)
	return f


## Basin, kinked wall and dam on [param f].
static func works(f: HeightField) -> Array:
	var out: Array = []
	var x0 := LAKE.position.x + 100.0
	var shore := LAKE.end.y
	var basin := PackedVector2Array(
		[
			Vector2(x0 + 60, shore),
			Vector2(x0, shore),
			Vector2(x0, shore + 40),
			Vector2(x0 + 60, shore + 40)
		]
	)
	out.append(WorksBuild.basin(f, basin, GROUND - LAKE_LEVEL, 3.0))
	var bank := RIVER_X + 13.0 + 1.0
	var a := Vector2(bank, -380.0)
	var b := Vector2(bank, -320.0)
	var c := b + (b - a).rotated(deg_to_rad(-15.0))
	out.append(WorksBuild.wall(f, "mauer", PackedVector2Array([a, b, c]), GROUND - RIVER_LEVEL))
	var d := WorksBuild.dam(
		f, Vector2(RIVER_X - 110, DAM_Z), Vector2(RIVER_X + 110, DAM_Z), 12.0, true
	)
	out.append(d)
	return out.filter(func(w: Dictionary) -> bool: return not w.is_empty())


## Rise of the valley floor upstream of the dam (closes the valley, so the dam holds a lake).
static func _rise(z: float) -> float:
	return maxf(0.0, z - DAM_Z - 20.0) * RISE


## Ground: flat land, shallow lake bed, river valley in the north.
static func _height(c: Vector2) -> float:
	if LAKE.has_point(c):
		var d := minf(
			minf(c.x - LAKE.position.x, LAKE.end.x - c.x),
			minf(c.y - LAKE.position.y, LAKE.end.y - c.y)
		)
		return LAKE_LEVEL - minf(5.0, 0.3 + d * 0.12)
	var h := GROUND
	var out := LAKE.grow(10.0)
	if out.has_point(c):
		var e := minf(
			minf(c.x - out.position.x, out.end.x - c.x), minf(c.y - out.position.y, out.end.y - c.y)
		)
		h = lerpf(LAKE_LEVEL + 0.2, GROUND, clampf(1.0 - e / 10.0, 0.0, 1.0))
	# Steep bank on the west shore of the lake (rock grows only on slopes).
	if c.y > -150.0 and c.y < -100.0 and c.x < LAKE.position.x:
		h = maxf(h, GROUND + clampf((LAKE.position.x - c.x - 2.0) * 0.7, 0.0, 14.0))
	# Trench of the river, so its natural ground is lower than the banks.
	h = lerpf(-1.5, h, smoothstep(8.0, 20.0, absf(c.x - RIVER_X)))
	h += _rise(c.y)
	if c.y > VALLEY_Z:
		var rise := smoothstep(VALLEY_Z, VALLEY_Z + 80.0, c.y)
		h += rise * minf(30.0, maxf(0.0, absf(c.x - RIVER_X) - 25.0) * 0.4)
	return h
