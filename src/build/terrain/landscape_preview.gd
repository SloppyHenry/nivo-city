class_name LandscapePreview
extends RefCounted
## Small picture of a landscape before it is made: the whole generator on a coarse grid
## (`LandscapeNative.preview`, well under a second) drawn as shaded heights with sea, lakes,
## rivers and the town on top.

## Cells per side of the coarse grid.
const SIZE := 112
const SHADE := 0.55

## Duration of the last computation in ms.
static var last_ms := 0.0


## Picture for [param settings] on [param f] with the keep mask and core center; null
## without the library.
static func image(
	f: HeightField, settings: Dictionary, keep: PackedByteArray, center: Vector2
) -> Image:
	if not TerrainGenerator.available():
		return null
	var t0 := Time.get_ticks_usec()
	var d: Dictionary = ClassDB.class_call_static(
		TerrainGenerator.NATIVE,
		&"preview",
		LandscapeParams.pack(settings, center),
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT),
		keep,
		f.heights,
		SIZE
	)
	var img := _draw(d)
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return img


static func _draw(d: Dictionary) -> Image:
	var size: Vector2i = d["raster"]
	var h: PackedFloat32Array = d["hoehen"]
	var water: PackedByteArray = d["wasser"]
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	for iz: int in size.y:
		for ix: int in size.x:
			var i := iz * size.x + ix
			img.set_pixel(ix, iz, _ground(h, size, ix, iz, water[i] != 0))
	for l: Dictionary in d["seen"]:
		for c: int in l["zellen"] as PackedInt32Array:
			img.set_pixel(
				c % size.x, c / size.x, NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.4)
			)
	for r: PackedFloat32Array in d["fluesse"]:
		_river(img, r, d)
	return img


static func _ground(h: PackedFloat32Array, size: Vector2i, ix: int, iz: int, sea: bool) -> Color:
	if sea:
		return NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.2)
	var y := h[iz * size.x + ix]
	var dx := h[iz * size.x + mini(ix + 1, size.x - 1)] - y
	var dz := h[mini(iz + 1, size.y - 1) * size.x + ix] - y
	var light := clampf(0.75 - (dx + dz) * 0.04, 0.2, 1.2)
	var base := NeonPalette.GRASS.lerp(NeonPalette.SAND, clampf(y / 40.0, 0.0, 1.0))
	base = base.lerp(NeonPalette.SNOW, clampf((y - 60.0) / 140.0, 0.0, 1.0) * 0.8)
	return base.lightened(0.25).darkened(SHADE * (1.0 - clampf(light, 0.0, 1.0)))


## River [param r] as a line of its width (at least one pixel).
static func _river(img: Image, r: PackedFloat32Array, d: Dictionary) -> void:
	var size: Vector2i = d["raster"]
	var org: Vector2 = d["ursprung"]
	var cell := float(d["zelle"])
	for i: int in range(0, r.size(), WaterSet.STRIDE):
		var p := (Vector2(r[i], r[i + 1]) - org) / cell
		var w := maxi(0, int(r[i + 2] / cell * 0.5))
		for oz: int in range(-w, w + 1):
			for ox: int in range(-w, w + 1):
				var q := Vector2i(int(p.x) + ox, int(p.y) + oz)
				if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y:
					img.set_pixel(q.x, q.y, NeonPalette.WATER_SPARK)
