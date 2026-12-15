class_name DeckArt
extends RefCounted
## Pixel-art Steam Deck for the controls tab ([DeckPicture]), painted once into an image.
## [method build] returns the picture and its parts; no input here.

const SIZE := Vector2i(176, 76)
## Face button labels: 3×5 letters, 5×5 PlayStation symbols ("#" = lit pixel).
const GLYPHS := {
	"A": [".#.", "#.#", "###", "#.#", "#.#"],
	"B": ["##.", "#.#", "##.", "#.#", "##."],
	"X": ["#.#", "#.#", ".#.", "#.#", "#.#"],
	"Y": ["#.#", "#.#", ".#.", ".#.", ".#."],
	"Kreuz": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
	"Kreis": [".###.", "#...#", "#...#", "#...#", ".###."],
	"Quadrat": ["#####", "#...#", "#...#", "#...#", "#####"],
	"Dreieck": ["..#..", ".#.#.", ".#.#.", "#...#", "#####"],
}
## Left half: [button or -1, shape, fixed name, fixed job]; the right half mirrors it with
## [constant RIGHT]. Shapes: ["c", centre, radius] or ["r", rect, corner radius].
const LEFT := [
	[-1, ["r", Rect2i(18, 1, 20, 7), 2.0], "LT", "Bremse"],
	[JOY_BUTTON_LEFT_SHOULDER, ["r", Rect2i(13, 4, 30, 7), 3.0], "", ""],
	[JOY_BUTTON_BACK, ["r", Rect2i(50, 10, 6, 3), 1.0], "", ""],
	[JOY_BUTTON_LEFT_STICK, ["c", Vector2(42.5, 23.5), 9.0], "", ""],
	[JOY_BUTTON_DPAD_UP, ["r", Rect2i(18, 16, 5, 5), 0.0], "", ""],
	[JOY_BUTTON_DPAD_LEFT, ["r", Rect2i(13, 21, 5, 5), 0.0], "", ""],
	[JOY_BUTTON_DPAD_RIGHT, ["r", Rect2i(23, 21, 5, 5), 0.0], "", ""],
	[JOY_BUTTON_DPAD_DOWN, ["r", Rect2i(18, 26, 5, 5), 0.0], "", ""],
	[-1, ["r", Rect2i(24, 36, 22, 22), 3.0], "Pad", "Steam Input"],
	[JOY_BUTTON_PADDLE2, ["r", Rect2i(16, 71, 9, 4), 1.0], "", ""],
	[JOY_BUTTON_PADDLE4, ["r", Rect2i(28, 71, 9, 4), 1.0], "", ""],
]
## Right half: button and fixed texts per row of [constant LEFT]; null shapes mirror the
## left one, the face buttons have their own.
const RIGHT := [
	[-1, null, "RT", "Gas"],
	[JOY_BUTTON_RIGHT_SHOULDER, null, "", ""],
	[JOY_BUTTON_START, null, "", ""],
	[JOY_BUTTON_RIGHT_STICK, null, "", ""],
	[JOY_BUTTON_Y, ["c", Vector2(155.5, 16.5), 4.0], "", ""],
	[JOY_BUTTON_X, ["c", Vector2(148.5, 23.5), 4.0], "", ""],
	[JOY_BUTTON_B, ["c", Vector2(162.5, 23.5), 4.0], "", ""],
	[JOY_BUTTON_A, ["c", Vector2(155.5, 30.5), 4.0], "", ""],
	[-1, null, "Pad", "Maus (Steam Input)"],
	[JOY_BUTTON_PADDLE1, null, "", ""],
	[JOY_BUTTON_PADDLE3, null, "", ""],
]
const SCREEN := Rect2i(61, 13, 54, 33)

const OUTLINE := NeonPalette.SIGN_PANEL
const BODY: Array[Color] = [NeonPalette.SIDEWALK, NeonPalette.SIDEWALK_JOINT, NeonPalette.ASPHALT]
const PART: Array[Color] = [NeonPalette.CURB, NeonPalette.SIDEWALK_JOINT, NeonPalette.ROOF_PROP]
const DARK: Array[Color] = [NeonPalette.ASPHALT, NeonPalette.CURB, NeonPalette.SIGN_PANEL]
const WELL: Array[Color] = [NeonPalette.ASPHALT, NeonPalette.SIGN_PANEL, NeonPalette.CURB]
const PAD: Array[Color] = [NeonPalette.ROOF_PROP, NeonPalette.CURB, NeonPalette.ASPHALT]

static var _built: Dictionary = {}


## {"texture": ImageTexture, "spots": Array of {button, box, texture, column, name, job,
## centre}} in list order: left column top to bottom, then the right one.
static func build() -> Dictionary:
	if not _built.is_empty():
		return _built
	var art := DeckRaster.new(SIZE.x, SIZE.y)
	var spots: Array[Dictionary] = []
	for column: int in 2:
		for row: int in LEFT.size():
			spots.append(_spot(art, column, row))
	_paint_shell(art, spots)
	DeckScreen.paint(art, SCREEN)
	_paint_parts(art, spots)
	_built = {"texture": ImageTexture.create_from_image(art.image), "spots": spots}
	return _built


## Draws glyph [param rows] centred on [param centre] (art pixels) of the picture at [param at].
static func draw_glyph(
	canvas: CanvasItem, at: Vector2, centre: Vector2, rows: Array, scale: float
) -> void:
	var width := str(rows[0]).length()
	var corner := at + (centre - Vector2(width / 2, 2)).floor() * scale
	for y: int in rows.size():
		for x: int in width:
			if str(rows[y])[x] == "#":
				canvas.draw_rect(
					Rect2(corner + Vector2(x, y) * scale, Vector2.ONE * scale), NeonPalette.MOON
				)


static func _spot(art: DeckRaster, column: int, row: int) -> Dictionary:
	var left: Array = LEFT[row]
	var entry: Array = left if column == 0 else RIGHT[row]
	var shape: Array = left[1] if entry[1] == null else entry[1]
	if column == 1 and entry[1] == null:
		shape = _mirror(shape)
	var mask := art.new_mask()
	var box := _add(art, mask, shape)
	return {
		"button": entry[0],
		"shape": shape,
		"mask": mask,
		"box": box,
		"texture": art.mask_texture(mask, box),
		"column": column,
		"name": entry[2],
		"job": entry[3],
		"centre": Vector2(box.position) + Vector2(box.size) * 0.5,
	}


static func _add(art: DeckRaster, mask: BitMap, shape: Array) -> Rect2i:
	if shape[0] == "c":
		return art.circle(mask, shape[1], shape[2])
	return art.round_rect(mask, shape[1], shape[2])


static func _mirror(shape: Array) -> Array:
	if shape[0] == "c":
		var centre: Vector2 = shape[1]
		return ["c", Vector2(SIZE.x - centre.x, centre.y), shape[2]]
	var rect: Rect2i = shape[1]
	var x := SIZE.x - rect.position.x - rect.size.x
	return ["r", Rect2i(x, rect.position.y, rect.size.x, rect.size.y), shape[2]]


## Triggers and shoulders behind the body, then the body with a violet rim.
static func _paint_shell(art: DeckRaster, spots: Array[Dictionary]) -> void:
	for spot: Dictionary in spots:
		var box: Rect2i = spot["box"]
		if box.position.y <= 4:
			art.paint(spot["mask"], box, DARK if spot["button"] < 0 else PART, OUTLINE)
	var body := art.new_mask()
	art.round_rect(body, Rect2i(6, 7, 164, 48), 16.0)
	art.circle(body, Vector2(28.0, 46.0), 24.0)
	art.circle(body, Vector2(148.0, 46.0), 24.0)
	var rim: Array[Vector2i] = []
	for y: int in SIZE.y:
		for x: int in SIZE.x:
			var p := Vector2i(x, y)
			if not art.has(body, p) and not art.edge(body, p) and _near(art, body, p):
				rim.append(p)
	art.paint(body, Rect2i(Vector2i.ZERO, SIZE), BODY, OUTLINE, 0.35)
	for p: Vector2i in rim:
		if art.image.get_pixelv(p).a == 0.0:
			art.put(p, NeonPalette.NEON_VIOLET.darkened(0.45))


## true if [param p] is two pixels from [param mask] (diagonals count).
static func _near(art: DeckRaster, mask: BitMap, p: Vector2i) -> bool:
	for step: Vector2i in [
		Vector2i(2, 0),
		Vector2i(-2, 0),
		Vector2i(0, 2),
		Vector2i(0, -2),
		Vector2i(1, 1),
		Vector2i(-1, 1),
		Vector2i(1, -1),
		Vector2i(-1, -1),
	]:
		if art.has(mask, p + step):
			return true
	return false


static func _paint_parts(art: DeckRaster, spots: Array[Dictionary]) -> void:
	var cross := art.new_mask()
	art.round_rect(cross, Rect2i(13, 21, 15, 5), 1.0)
	art.round_rect(cross, Rect2i(18, 16, 5, 15), 1.0)
	art.paint(cross, Rect2i(13, 16, 15, 15), DARK, OUTLINE)
	for steam: Rect2i in [Rect2i(51, 44, 5, 4), Rect2i(SIZE.x - 56, 44, 5, 4)]:
		var decor := art.new_mask()
		art.paint(decor, art.round_rect(decor, steam, 1.0), DARK, OUTLINE)
	for spot: Dictionary in spots:
		var button: int = spot["button"]
		var mask: BitMap = spot["mask"]
		var box: Rect2i = spot["box"]
		if button == JOY_BUTTON_LEFT_STICK or button == JOY_BUTTON_RIGHT_STICK:
			_paint_stick(art, mask, box, spot["centre"])
		elif button >= JOY_BUTTON_DPAD_UP and button <= JOY_BUTTON_DPAD_RIGHT:
			art.put(Vector2i(spot["centre"]), NeonPalette.CURB)
		elif button < 0 and box.size.y > 10:
			_paint_trackpad(art, mask, box)
		elif box.position.y > 4:
			art.paint(mask, box, DARK if box.size.y < 4 else PART, OUTLINE)


static func _paint_stick(art: DeckRaster, well: BitMap, box: Rect2i, centre: Vector2) -> void:
	art.paint(well, box, WELL, OUTLINE)
	var cap := art.new_mask()
	art.paint(cap, art.circle(cap, centre - Vector2(0.0, 0.5), 6.0), PART, OUTLINE)
	var dish := art.new_mask()
	var dish_colors: Array[Color] = [PART[2], PART[2], PART[0]]
	art.paint(dish, art.circle(dish, centre, 3.0), dish_colors, Color(0, 0, 0, 0))


static func _paint_trackpad(art: DeckRaster, mask: BitMap, box: Rect2i) -> void:
	art.paint(mask, box, PAD, OUTLINE)
	for y: int in range(box.position.y + 3, box.end.y - 2, 3):
		for x: int in range(box.position.x + 3, box.end.x - 2, 3):
			art.put(Vector2i(x, y), NeonPalette.SIDEWALK)
