class_name MapPreview
extends RefCounted
## Vorschaubild einer Karte (B6): reine Bild-Pixeloperationen, keine Szene.
## Maßstab wird aus den Kartengrenzen berechnet; alles aus [NeonPalette].

const MAX_IMAGE_BYTES := 4 * 1024 * 1024


## Bild [map] in [size] Pixeln; Hintergrund, Straßen, Wasser, Gebäude, Start.
static func render(map: MapData, size: Vector2i = Vector2i(256, 160)) -> Image:
	var img := Image.create(maxi(1, size.x), maxi(1, size.y), false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	if map == null:
		return img
	var box := _box(map)
	var index := MapGeometry.node_index(map)
	var scale := Vector2(
		float(img.get_width()) / maxf(1.0, box.size.x),
		float(img.get_height()) / maxf(1.0, box.size.y)
	)
	_draw_canal(img, map, box, scale)
	for seg: Dictionary in map.segments:
		var line := MapGeometry.polyline(seg, index)
		if line.size() < 2:
			continue
		var color := _color_for(seg)
		var width := 2 if str(seg.get("kind", "")) == "strasse" else 1
		for i: int in line.size() - 1:
			_line(img, _to_px(line[i], box, scale), _to_px(line[i + 1], box, scale), color, width)
	for b: Dictionary in map.buildings_placed:
		var p := _to_px(Vector2(float(b.get("x", 0.0)), float(b.get("z", 0.0))), box, scale)
		_dot(img, p, NeonPalette.WINDOW_WARM, 1)
	var start := Vector2(
		float(map.player_start.get("x", 0.0)), float(map.player_start.get("z", 0.0))
	)
	_dot(img, _to_px(start, box, scale), NeonPalette.NEON_PINK, 3)
	return img


static func _box(map: MapData) -> Rect2:
	var b := map.bounds
	if b.size.x <= 0.0 or b.size.y <= 0.0:
		return Rect2(-500.0, -500.0, 1000.0, 1000.0)
	return b


static func _to_px(p: Vector2, box: Rect2, scale: Vector2) -> Vector2i:
	return Vector2i(int((p.x - box.position.x) * scale.x), int((p.y - box.position.y) * scale.y))


static func _color_for(seg: Dictionary) -> Color:
	var kind := str(seg.get("kind", ""))
	if kind == "gleis":
		return NeonPalette.TRACK_RAIL
	if kind == "parkweg":
		return NeonPalette.PATH_PARK
	if kind == "bruecke":
		return NeonPalette.BRIDGE_GLOW
	var cls := str(seg.get("class", ""))
	if cls == "MAIN" or cls == "BOULEVARD" or cls == "HIGHWAY":
		return NeonPalette.MARKING_YELLOW
	return NeonPalette.SIDEWALK


static func _draw_canal(img: Image, map: MapData, box: Rect2, scale: Vector2) -> void:
	if map.canal.size() != 4:
		return
	var r := Rect2(
		_to_px(Vector2(map.canal[0], map.canal[1]), box, scale),
		(
			_to_px(Vector2(map.canal[2], map.canal[3]), box, scale)
			- _to_px(Vector2(map.canal[0], map.canal[1]), box, scale)
		)
	)
	_fill(img, r, NeonPalette.WATER)


static func _fill(img: Image, r: Rect2, c: Color) -> void:
	var x0 := clampi(r.position.x, 0, img.get_width() - 1)
	var y0 := clampi(r.position.y, 0, img.get_height() - 1)
	var x1 := clampi(r.position.x + r.size.x, 0, img.get_width() - 1)
	var y1 := clampi(r.position.y + r.size.y, 0, img.get_height() - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			img.set_pixel(x, y, c)


## Bresenham-Linie mit halber Strichbreite.
static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color, width: int) -> void:
	var x0 := a.x
	var y0 := a.y
	var x1 := b.x
	var y1 := b.y
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	for _i: int in 4096:
		_dot(img, Vector2i(x0, y0), c, width)
		if x0 == x1 and y0 == y1:
			return
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


static func _dot(img: Image, p: Vector2i, c: Color, radius: int) -> void:
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			if dx * dx + dy * dy > radius * radius:
				continue
			var x := p.x + dx
			var y := p.y + dy
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, c)


## PNG unter `<dir>/vorschau.png` ablegen (Ordner wird angelegt).
static func save(map: MapData, dir: String) -> bool:
	if dir.is_empty() or map == null:
		return false
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return false
	var img := render(map)
	var err := img.save_png(dir.path_join("vorschau.png"))
	return err == OK


## Vorschaubild laden; null bei fehlender oder kaputter Datei.
static func load_image(dir: String) -> Image:
	if dir.is_empty():
		return null
	var path := dir.path_join("vorschau.png")
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MAX_IMAGE_BYTES:
		return null
	var bytes := f.get_buffer(int(f.get_length()))
	f.close()
	if bytes.is_empty():
		return null
	var img := Image.new()
	return img if img.load_png_from_buffer(bytes) == OK and not img.is_empty() else null
