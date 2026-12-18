class_name MapWaterPaint
extends RefCounted
## Rivers and lakes of the map (`gelaende.gewaesser`) in the map preview image.


## Paints the water bodies of [param map] onto [param img] ([param box] in world m, [param scale]
## pixels per m) and returns the image.
static func paint(img: Image, map: MapData, box: Rect2, scale: Vector2, px: int) -> Image:
	var list: Variant = map.terrain.get("gewaesser")
	if img == null or not list is Array or (list as Array).is_empty():
		return img
	var f := TerrainCodec.decode(map.terrain)
	if f == null:
		return img
	for l: Dictionary in f.waters.lakes:
		for ci: int in l["zellen"] as PackedInt32Array:
			var c := f.origin + Vector2(ci % f.cols, ci / f.cols) * f.cell
			_rect(
				img,
				Rect2(c, Vector2.ONE * f.cell),
				box,
				scale,
				NeonPalette.WATER_SPARK.darkened(0.4)
			)
	for r: PackedFloat32Array in f.waters.rivers:
		for i: int in range(WaterSet.STRIDE, r.size(), WaterSet.STRIDE):
			var a := Vector2(r[i - WaterSet.STRIDE], r[i - WaterSet.STRIDE + 1])
			var b := Vector2(r[i], r[i + 1])
			var half := maxf(r[i + 2] * 0.5, 0.75 * px / maxf(scale.x, 1e-6))
			_rect(
				img,
				Rect2((a + b) * 0.5, Vector2.ZERO).grow(half),
				box,
				scale,
				NeonPalette.WATER_SPARK
			)
	return img


static func _rect(img: Image, r: Rect2, box: Rect2, scale: Vector2, c: Color) -> void:
	var p := Vector2i(((r.position - box.position) * scale).floor())
	var s := Vector2i(((r.size) * scale).ceil()).max(Vector2i.ONE)
	img.fill_rect(Rect2i(p, s).intersection(Rect2i(Vector2i.ZERO, img.get_size())), c)
