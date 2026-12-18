class_name P2Map
extends RefCounted
## Test map of the bridge and tunnel run: 1 km, flat land at 12 m, a river (level 10 m)
## along x = -250, a mountain (70 m) around (300, -300). Saved below [member MapLibrary.root].

const GROUND := 12.0
const RIVER_X := -250.0
const LEVEL := 10.0
const PEAK := Vector2(300.0, -300.0)


## Creates and saves the map; returns its folder.
static func create() -> String:
	var m := MapTemplates.create(MapTemplates.KIND_EMPTY, 1, 7, "Brücken und Tunnel")
	var f := HeightField.create(m.bounds.grow(MapTemplates.MARGIN))
	for iz: int in f.rows:
		for ix: int in f.cols:
			var c := f.center_of(ix, iz)
			var d := c.distance_to(PEAK)
			var hill := 70.0 * (0.5 + 0.5 * cos(PI * clampf(d / 230.0, 0.0, 1.0)))
			f.heights[f.idx(ix, iz)] = GROUND + hill
	var r := PackedFloat32Array()
	for z: float in [-700.0, -350.0, 0.0, 350.0, 700.0]:
		r.append_array(PackedFloat32Array([RIVER_X, z, 26.0, 2.5, LEVEL]))
	f.waters.add_river(r)
	m.terrain = TerrainCodec.encode(f)
	var id := MapLibrary.save_as(m, "Brücken und Tunnel")
	return MapLibrary.user_dir(id)
