class_name CatalogThumbs
extends RefCounted
## Loads real 3D thumbnails (buildings & greenery) and generates crisp 64x64 Neon-Voxel
## thumbnails for all 10 road types, terrain brushes, districts, start and demolish tools.

const SIZE := 64
const GREENERY_DIR := "res://assets/textures/greenery_thumbs"
const BUILDING_DIR := "res://assets/textures/building_thumbs"

static var _cache: Dictionary = {}
static var _building_list: Array = []


## Real 3D building thumbnail ("group/model"); null if missing.
static func building(key: String) -> Texture2D:
	return BuildHelp.thumb_of(key)


## Real 3D greenery/furniture thumbnail of model "group/name"; null if missing.
static func greenery(key: String) -> Texture2D:
	var path := greenery_path(key)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func greenery_path(key: String) -> String:
	return "%s/%s.png" % [GREENERY_DIR, key.replace("/", "__")]


## Picture of a plant mix: three of its [param keys] side by side.
static func mix(preset: String, keys: Array) -> Texture2D:
	var id := "mix_" + preset
	if _cache.has(id):
		return _cache[id] as Texture2D
	var out := Image.create(SIZE * 2, SIZE * 2, false, Image.FORMAT_RGBA8)
	var spots: Array[Vector2i] = [Vector2i(0, 4), Vector2i(48, 4), Vector2i(24, 44)]
	for i: int in mini(spots.size(), keys.size()):
		var tex := greenery(str(keys[i * (keys.size() - 1) / (spots.size() - 1)]))
		if tex == null:
			continue
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(80, 80)
		out.blend_rect(img, Rect2i(0, 0, 80, 80), spots[i])
	var made := ImageTexture.create_from_image(out)
	_cache[id] = made
	return made


## Scans all 142 building thumbnails: [label, quarter, key, tex_path].
static func all_buildings() -> Array:
	if not _building_list.is_empty():
		return _building_list
	_building_list = _scan_dir(BUILDING_DIR)
	return _building_list


## [method ResourceLoader.list_directory] also works in the exported game, where only the
## imported files exist and a plain directory listing finds no `.png`.
static func _scan_dir(dir_path: String) -> Array:
	var out: Array = []
	var files: Array[String] = []
	for f: String in ResourceLoader.list_directory(dir_path):
		if f.ends_with(".png"):
			files.append(f)
	files.sort()
	for f: String in files:
		var base := f.get_basename()
		var parts := base.split("__", false, 1)
		var grp := parts[0] if parts.size() > 1 else "sonstige"
		var raw_name := parts[1] if parts.size() > 1 else base
		var key := "%s/%s" % [grp, raw_name]
		var label := raw_name.replace("_", " ").capitalize()
		out.append([label, grp.capitalize(), key, "%s/%s" % [dir_path, f]])
	return out


## Representative 3D building thumbnail for a district/quarter name.
static func district(quarter: String) -> Texture2D:
	var q_low := quarter.to_lower()
	for entry: Array in all_buildings():
		if str(entry[1]).to_lower() == q_low:
			return load(str(entry[3])) as Texture2D
	return null


## Procedural 64x64 Neon-Voxel thumbnail for road class ("GRID", "BOULEVARD", etc.).
static func road(cls_name: String) -> Texture2D:
	var id := "road_" + cls_name
	if _cache.has(id):
		return _cache[id] as Texture2D
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	_draw_road_thumb(img, cls_name)
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


## Procedural 64x64 Neon-Voxel thumbnail for terrain brush mode index.
static func terrain(mode_idx: int) -> Texture2D:
	var id := "terrain_%d" % mode_idx
	if _cache.has(id):
		return _cache[id] as Texture2D
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	_draw_terrain_thumb(img, mode_idx)
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


## Procedural 64x64 Neon-Voxel thumbnail for utility tools ("start", "demolish", "select").
static func utility(kind: String) -> Texture2D:
	var id := "util_" + kind
	if _cache.has(id):
		return _cache[id] as Texture2D
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	_draw_utility_thumb(img, kind)
	var tex := ImageTexture.create_from_image(img)
	_cache[id] = tex
	return tex


static func _draw_road_thumb(img: Image, cls: String) -> void:
	match cls:
		"FOREST":
			_rect(img, 0, 0, 64, 64, NeonPalette.FOREST)
			_rect(img, 24, 0, 16, 64, NeonPalette.WASTELAND)
			_dots_side(img, 10, NeonPalette.TREE_LEAF, 5)
			_dots_side(img, 52, NeonPalette.TREE_LEAF_ALT, 5)
		"GRAVEL":
			_rect(img, 0, 0, 64, 64, NeonPalette.MEADOW)
			_rect(img, 20, 0, 24, 64, NeonPalette.SAND)
			_rect(img, 20, 0, 2, 64, NeonPalette.STONE)
			_rect(img, 42, 0, 2, 64, NeonPalette.STONE)
		"FOOTPATH":
			_rect(img, 0, 0, 64, 64, NeonPalette.GRASS)
			_rect(img, 22, 0, 20, 64, NeonPalette.SIDEWALK)
			_rect(img, 22, 0, 2, 64, NeonPalette.NEON_GREEN)
			_rect(img, 40, 0, 2, 64, NeonPalette.NEON_GREEN)
		"HIGHWAY":
			_rect(img, 6, 0, 52, 64, NeonPalette.ASPHALT)
			_rect(img, 6, 0, 2, 64, NeonPalette.NEON_ORANGE)
			_rect(img, 56, 0, 2, 64, NeonPalette.NEON_ORANGE)
			_rect(img, 30, 0, 4, 64, NeonPalette.NEON_YELLOW)
			_dashes(img, 18, NeonPalette.MARKING_WHITE)
			_dashes(img, 44, NeonPalette.MARKING_WHITE)
		"BOULEVARD":
			_rect(img, 4, 0, 56, 64, NeonPalette.SIDEWALK)
			_rect(img, 10, 0, 44, 64, NeonPalette.ASPHALT)
			_rect(img, 28, 0, 8, 64, NeonPalette.GRASS)
			_dots_side(img, 32, NeonPalette.NEON_GREEN, 3)
			_dashes(img, 19, NeonPalette.MARKING_WHITE)
			_dashes(img, 45, NeonPalette.MARKING_WHITE)
			_dots_side(img, 7, NeonPalette.NEON_CYAN, 2)
			_dots_side(img, 57, NeonPalette.NEON_PINK, 2)
		"MAIN":
			_rect(img, 8, 0, 48, 64, NeonPalette.SIDEWALK)
			_rect(img, 14, 0, 36, 64, NeonPalette.ASPHALT)
			_rect(img, 30, 0, 1, 64, NeonPalette.MARKING_YELLOW)
			_rect(img, 33, 0, 1, 64, NeonPalette.MARKING_YELLOW)
			_dashes(img, 22, NeonPalette.MARKING_WHITE)
			_dashes(img, 42, NeonPalette.MARKING_WHITE)
		"RAMP":
			_rect(img, 14, 0, 36, 64, NeonPalette.ASPHALT)
			_rect(img, 14, 0, 3, 64, NeonPalette.NEON_CYAN)
			_rect(img, 47, 0, 3, 64, NeonPalette.NEON_CYAN)
			_dashes(img, 31, NeonPalette.NEON_YELLOW)
		"PEDESTRIAN":
			_rect(img, 12, 0, 40, 64, NeonPalette.SIDEWALK)
			for y: int in range(0, 64, 8):
				_rect(img, 19, y, 26, 1, NeonPalette.ASPHALT)
			_dots_side(img, 17, NeonPalette.LAMP_WARM, 3)
			_dots_side(img, 47, NeonPalette.LAMP_WARM, 3)
		"LANE":
			_rect(img, 12, 0, 40, 64, NeonPalette.SIDEWALK)
			_rect(img, 22, 0, 20, 64, NeonPalette.ASPHALT)
			_dots_side(img, 17, NeonPalette.LAMP_WARM, 2)
			_dots_side(img, 47, NeonPalette.LAMP_WARM, 2)
		"COLLECTOR":
			_rect(img, 10, 0, 44, 64, NeonPalette.SIDEWALK)
			_rect(img, 18, 0, 28, 64, NeonPalette.ASPHALT)
			_rect(img, 18, 0, 1, 64, NeonPalette.NEON_CYAN)
			_rect(img, 45, 0, 1, 64, NeonPalette.NEON_CYAN)
			_dashes(img, 31, NeonPalette.MARKING_WHITE)
		_:  # GRID
			_rect(img, 12, 0, 40, 64, NeonPalette.SIDEWALK)
			_rect(img, 19, 0, 26, 64, NeonPalette.ASPHALT)
			_rect(img, 19, 0, 1, 64, NeonPalette.CURB)
			_rect(img, 44, 0, 1, 64, NeonPalette.CURB)
			_dashes(img, 31, NeonPalette.MARKING_WHITE)


static func _draw_terrain_thumb(img: Image, mode_idx: int) -> void:
	var cols: Array[Color] = [
		NeonPalette.NEON_YELLOW,
		NeonPalette.NEON_CYAN,
		NeonPalette.NEON_GREEN,
		NeonPalette.NEON_VIOLET,
		NeonPalette.NEON_CYAN,
		NeonPalette.NEON_GREEN,
		NeonPalette.NEON_ORANGE,
		NeonPalette.NEON_PINK,
	]
	var accent: Color = cols[mode_idx % cols.size()]
	for y: int in range(8, 56, 8):
		_rect(img, 6, y, 52, 1, Color(NeonPalette.SIDEWALK_JOINT, 0.45))
	if mode_idx == 4:  # Wasser
		_rect(img, 6, 30, 52, 28, NeonPalette.WATER)
		for x: int in range(6, 58):
			var wy := 30 + roundi(sin(float(x) * 0.28) * 3.0)
			_rect(img, x, wy, 1, 2, NeonPalette.NEON_CYAN)
		return
	if mode_idx == 6:  # Boden malen
		_rect(img, 8, 12, 24, 40, NeonPalette.MEADOW)
		_rect(img, 32, 12, 24, 40, NeonPalette.SAND)
		_rect(img, 24, 22, 16, 16, NeonPalette.NEON_ORANGE)
		return
	for x: int in range(6, 58):
		var t := float(x - 32) / 22.0
		var bell := exp(-t * t * 2.2)
		var h := 44.0 - bell * 26.0
		if mode_idx == 1:
			h = 20.0 + bell * 26.0
		elif mode_idx == 2:
			h = 34.0 - sin(t * 2.0) * 6.0
		elif mode_idx == 3:
			h = 32.0
		elif mode_idx == 5:
			h = 24.0 if absf(t) < 0.7 else 44.0
		elif mode_idx == 7:
			h = 26.0 if x < 32 else 38.0
		var yi := clampi(roundi(h), 6, 56)
		_rect(img, x, yi, 1, 58 - yi, NeonPalette.GRASS)
		_rect(img, x, yi, 1, 2, accent)


static func _draw_utility_thumb(img: Image, kind: String) -> void:
	if kind == "start":
		_rect(img, 16, 0, 32, 64, NeonPalette.ASPHALT)
		_dashes(img, 31, NeonPalette.MARKING_WHITE)
		_rect(img, 24, 14, 3, 36, NeonPalette.UI_TEXT)
		_rect(img, 27, 14, 18, 13, NeonPalette.NEON_ORANGE)
	elif kind == "taxi" or kind == "bus":
		_rect(img, 0, 0, 64, 64, NeonPalette.SIDEWALK)
		_rect(img, 0, 0, 26, 64, NeonPalette.ASPHALT)
		var col := NeonPalette.NEON_YELLOW if kind == "taxi" else NeonPalette.NEON_CYAN
		_rect(img, 40, 12, 3, 44, NeonPalette.UI_TEXT)
		_rect(img, 32, 8, 20, 12, col)
		_rect(img, 4, 22 if kind == "taxi" else 14, 18, 26 if kind == "taxi" else 40, col)
	elif kind == "demolish":
		_rect(img, 16, 18, 32, 34, NeonPalette.ASPHALT)
		_rect(img, 16, 18, 32, 2, NeonPalette.SIDEWALK_JOINT)
		for i: int in 36:
			_rect(img, 14 + i, 14 + i, 3, 3, NeonPalette.NEON_PINK)
			_rect(img, 49 - i, 14 + i, 3, 3, NeonPalette.NEON_PINK)
	else:
		_rect(img, 14, 14, 36, 36, NeonPalette.ASPHALT)
		_rect(img, 14, 14, 36, 2, NeonPalette.NEON_CYAN)
		_rect(img, 14, 48, 36, 2, NeonPalette.NEON_CYAN)
		_rect(img, 14, 14, 2, 36, NeonPalette.NEON_CYAN)
		_rect(img, 48, 14, 2, 36, NeonPalette.NEON_CYAN)


static func _rect(img: Image, x0: int, y0: int, w: int, h: int, c: Color) -> void:
	var x1 := mini(SIZE, x0 + w)
	var y1 := mini(SIZE, y0 + h)
	for y: int in range(maxi(0, y0), y1):
		for x: int in range(maxi(0, x0), x1):
			img.set_pixel(x, y, c)


static func _dashes(img: Image, x: int, c: Color) -> void:
	for y: int in range(4, 60, 12):
		_rect(img, x, y, 2, 6, c)


static func _dots_side(img: Image, cx: int, c: Color, r: int) -> void:
	for cy: int in [12, 32, 52]:
		_rect(img, cx - r, cy - r, r * 2, r * 2, c)
