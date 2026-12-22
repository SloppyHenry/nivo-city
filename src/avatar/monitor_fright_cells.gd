class_name MonitorFrightCells
extends RefCounted
## Four frightened faces as an extra row below the expression atlas of [MonitorFace]. The atlas
## file comes from the asset package and stays as it is; the row is added when it is loaded.

const NAMES: Array[String] = ["angst_1", "angst_2", "angst_3", "angst_4"]
## Pixels of one atlas cell and where the faces start in it.
const CELL := Vector2i(16, 12)
const AT := Vector2i(1, 2)
const FACES: Array[Array] = [
	# Round eyes, open mouth.
	[
		".###.....###.",
		"#...#...#...#",
		"#.#.#...#.#.#",
		".###.....###.",
		".....###.....",
		"....#...#....",
		".....###.....",
	],
	# Eyes squeezed shut, mouth trembling.
	[
		"##.........##",
		"..##.....##..",
		"##.........##",
		".............",
		"...#...#.....",
		"..#.#.#.#.#..",
		".....#...#...",
	],
	# Tiny pupils, wide shouting mouth.
	[
		"####.....####",
		"#..#.....#..#",
		"####.....####",
		"....#####....",
		"....#...#....",
		"....#...#....",
		"....#####....",
	],
	# Raised brows, crooked mouth.
	[
		"..##.....##..",
		"##.........##",
		"..##.....##..",
		"..##.....##..",
		".............",
		"...##.##.....",
		"..#..#..###..",
	],
]


## [param base] with the row of frightened faces below it.
static func extend(base: Texture2D) -> Texture2D:
	var src := base.get_image()
	if src == null:
		return base
	src.convert(Image.FORMAT_RGB8)
	var size := src.get_size()
	var img := Image.create_empty(size.x, size.y + CELL.y, false, Image.FORMAT_RGB8)
	img.blit_rect(src, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	for i: int in FACES.size():
		_draw(img, FACES[i], Vector2i(i * CELL.x, size.y) + AT)
	return ImageTexture.create_from_image(img)


## The mask's red channel is the face color.
static func _draw(img: Image, rows: Array, at: Vector2i) -> void:
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in row.length():
			if row[x] == "#":
				img.set_pixelv(at + Vector2i(x, y), Color.RED)
