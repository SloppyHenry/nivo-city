class_name TerrainGround
extends RefCounted
## Ground patterns of the terrain shaders (terrain_core.gdshaderinc): layered textures, their
## mean colors, the ground kinds of the map and what lies near streets and water. Only the
## look; heights, collision and map format do not know it.

const PATTERNS := preload("res://assets/textures/ground/ground_patterns.png")
const NORMALS := preload("res://assets/textures/ground/ground_normals.png")
## Mean colors (linear) of meadow, earth, gravel, sand, rock, mud and forest floor, printed
## by tools/dev/bilder/ground_atlas.py.
const MEANS: PackedVector3Array = [
	Vector3(0.1041, 0.1312, 0.0442),
	Vector3(0.1372, 0.11, 0.0868),
	Vector3(0.1455, 0.1132, 0.0786),
	Vector3(0.1516, 0.1094, 0.0562),
	Vector3(0.1395, 0.1122, 0.0773),
	Vector3(0.1394, 0.1129, 0.0561),
	Vector3(0.172, 0.1152, 0.0514),
]
## Tint of the kinds against each other (all patterns are equally bright): greener meadow,
## darker earth, pale sand and rock, dark wet mud.
const TINTS: PackedVector3Array = [
	Vector3(0.62, 0.98, 0.95),
	Vector3(0.9, 0.78, 0.6),
	Vector3(1.05, 1.15, 1.25),
	Vector3(1.5, 1.6, 1.6),
	Vector3(1.1, 1.22, 1.35),
	Vector3(0.62, 0.62, 0.62),
	Vector3(0.66, 0.64, 0.57),
]
## Slope of the noise (per texture pixel) that fills its color channel.
const NOISE_SLOPE := 0.08
const MIX := &"GroundMixNative"
## Nearness map: street, nothing, water.
const WAY := 0
const NOTHING := 128
const WATER := 255
## Water reaches this much further than its surface (m).
const SHORE_M := 5.0

## Weak references to all materials with the patterns, and what the last map gave them.
static var _mats: Array[WeakRef] = []
static var _map := {}
static var _noise: ImageTexture
## The rule of the shader on the CPU (Rust); null without the library.
static var _mix: RefCounted


## Gives the terrain material [param mat] everything but the map; [param plain] = mean colors
## only (see-through terrain).
static func dress(mat: ShaderMaterial, plain := false) -> void:
	mat.set_shader_parameter(&"ground_patterns", PATTERNS)
	mat.set_shader_parameter(&"ground_normals", NORMALS)
	mat.set_shader_parameter(&"ground_noise", noise_texture())
	mat.set_shader_parameter(&"ground_mean", MEANS)
	mat.set_shader_parameter(&"ground_tint", TINTS)
	mat.set_shader_parameter(&"sea_color", NeonPalette.WATER.lightened(0.25))
	mat.set_shader_parameter(&"moon_color", NeonPalette.MOON)
	mat.set_shader_parameter(&"shade_color", shade())
	mat.set_shader_parameter(&"moon_dir", NightEnvironment.MOON_DIRECTION.normalized())
	mat.set_meta(&"plain", plain)
	_mats = _mats.filter(func(r: WeakRef) -> bool: return r.get_ref() != null)
	_mats.append(weakref(mat))
	_show_map(mat)
	_show_detail(mat)


## Color of the ground away from the moon.
static func shade() -> Color:
	return NeonPalette.MOON.lerp(NeonPalette.WATER_SPARK, 0.5)


## The graphics options changed.
static func refresh() -> void:
	for r: WeakRef in _mats:
		if r.get_ref() != null:
			_show_detail(r.get_ref())


## Shows ground kinds and nearness of [param f] on all terrain materials ([param near] from
## [method near_image]).
static func publish(f: HeightField, near: Image) -> void:
	var soil := Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_L8, f.soil)
	var size := Vector2(f.cols, f.rows) * f.cell
	_map = {
		"soil": ImageTexture.create_from_image(soil),
		"near": ImageTexture.create_from_image(near),
		"rect": Vector4(f.origin.x, f.origin.y, size.x, size.y),
	}
	for r: WeakRef in _mats:
		if r.get_ref() != null:
			_show_map(r.get_ref())
	var rule := mix()
	if rule != null:
		rule.call(
			&"set_map",
			f.soil,
			Vector2i(f.cols, f.rows),
			near.get_data(),
			near.get_size(),
			_map["rect"]
		)


## `GroundMixNative`: tells where the terrain shows meadow, as the shader does; null without
## the library.
static func mix() -> RefCounted:
	if _mix == null and ClassDB.class_exists(MIX):
		_mix = ClassDB.instantiate(MIX) as RefCounted
		var noise := RoadTextures.puddle_texture().get_image()
		noise.convert(Image.FORMAT_R8)
		_mix.call(&"set_noise", noise.get_data(), noise.get_width())
	return _mix


## Cells of [param f] in the rivers and lakes of the world map, which the field itself does not
## know; empty without any. Canals with quays are left out: no mud beside a paved bank. Main
## thread only.
static func city_water(f: HeightField) -> PackedByteArray:
	if not WaterQuery.has_city_water():
		return PackedByteArray()
	var water := WaterQuery.native()
	if water == null:
		return PackedByteArray()
	var out: PackedByteArray = water.call(&"wet_mask", f.origin, f.cell, f.cols, f.rows)
	for line: PackedVector2Array in f.waters.harbours.outlines() if not out.is_empty() else []:
		var box := Rect2(line[0], Vector2.ZERO)
		for p: Vector2 in line:
			box = box.expand(p)
		var a := f.cell_of(box.position.x, box.position.y)
		var b := f.cell_of(box.end.x, box.end.y)
		for iz: int in range(a.y - 1, b.y + 2):
			for ix: int in range(a.x - 1, b.x + 2):
				if not is_nan(f.waters.harbours.depth_near(f.center_of(ix, iz))):
					out[f.idx(ix, iz)] = 0
	return out


## Streets of [param plan] (may be null), water of [param f] and [param city] ([method
## city_water]) as brightness, half as fine as the grid, so all fade out softly. Runs on a
## worker thread.
static func near_image(f: HeightField, plan: StreetPlanData, city := PackedByteArray()) -> Image:
	var out := PackedByteArray()
	out.resize(f.cols * f.rows)
	out.fill(NOTHING)
	_mark(out, TerrainBrush.road_mask(f, plan), WAY)
	_mark(out, f.water, WATER)
	_mark(out, city, WATER)
	_mark(out, _river_mask(f), WATER)
	for lake: Dictionary in f.waters.lakes:
		for ci: int in lake["zellen"] as PackedInt32Array:
			out[ci] = WATER
	var img := Image.create_from_data(f.cols, f.rows, false, Image.FORMAT_L8, out)
	img.resize(maxi(f.cols / 2, 1), maxi(f.rows / 2, 1), Image.INTERPOLATE_BILINEAR)
	return img


## Writes [param value] into every cell of [param out] that is set in [param mask].
static func _mark(out: PackedByteArray, mask: PackedByteArray, value: int) -> void:
	var i := mask.find(1)
	while i >= 0:
		out[i] = value
		i = mask.find(1, i + 1)


static func _river_mask(f: HeightField) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(f.cols * f.rows)
	for r: PackedFloat32Array in f.waters.rivers:
		for i: int in range(0, r.size() - WaterSet.STRIDE, WaterSet.STRIDE):
			var j := i + WaterSet.STRIDE
			var ends: Array[Vector3] = [Vector3(r[i], 0.0, r[i + 1]), Vector3(r[j], 0.0, r[j + 1])]
			TerrainBrush._mask_line(f, ends, r[i + 2] * 0.5 + SHORE_M, mask)
	return mask


static func _show_map(mat: ShaderMaterial) -> void:
	if _map.is_empty():
		return
	mat.set_shader_parameter(&"ground_soil", _map["soil"])
	mat.set_shader_parameter(&"ground_near", _map["near"])
	mat.set_shader_parameter(&"ground_rect", _map["rect"])


## Detail of the shaders by light quality: 1 low, 2 medium, 3 from high on; 0 = mean colors.
## Materials from [method follow] change their shader instead.
static func _show_detail(mat: ShaderMaterial) -> void:
	var quality: int = Settings.data.graphics.light_quality
	var level := clampi(quality - SettingsOptions.Quality.LOW + 1, 1, 3)
	if mat.has_meta(&"fine"):
		mat.shader = mat.get_meta(&"fine" if level >= 3 else &"simple")
		return
	mat.set_shader_parameter(&"detail", 0 if mat.get_meta(&"plain", false) else level)


## Gives [param mat] (paths) the shader [param fine] from high light quality on, below it
## [param simple], now and whenever the graphics options change.
static func follow(mat: ShaderMaterial, fine: Shader, simple: Shader) -> void:
	mat.set_meta(&"fine", fine)
	mat.set_meta(&"simple", simple)
	_mats.append(weakref(mat))
	_show_detail(mat)


## Puddle noise with its slope in green (x) and blue (y), so the shader gets both in one read.
static func noise_texture() -> ImageTexture:
	if _noise != null:
		return _noise
	var src := RoadTextures.puddle_texture().get_image()
	var n := src.get_width()
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y: int in n:
		for x: int in n:
			var dx := src.get_pixel((x + 1) % n, y).r - src.get_pixel((x + n - 1) % n, y).r
			var dy := src.get_pixel(x, (y + 1) % n).r - src.get_pixel(x, (y + n - 1) % n).r
			var slope := Vector2(dx, dy) * 0.25 / NOISE_SLOPE + Vector2(0.5, 0.5)
			img.set_pixel(x, y, Color(src.get_pixel(x, y).r, slope.x, slope.y))
	img.generate_mipmaps()
	_noise = ImageTexture.create_from_image(img)
	return _noise
