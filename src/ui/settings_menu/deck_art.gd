class_name DeckArt
extends RefCounted
## Pixel-art Steam Deck for the controls tab ([DeckPicture]), painted once into an image.
## [method build] returns the picture and its parts; no input here.

const SIZE := Vector2i(240, 99)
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
## Colours of the face buttons by place (top yellow, left blue, right red, bottom green).
const FACE_COLORS := {
	JOY_BUTTON_Y: NeonPalette.NEON_YELLOW,
	JOY_BUTTON_X: NeonPalette.NEON_CYAN,
	JOY_BUTTON_B: NeonPalette.SIGNAL_RED,
	JOY_BUTTON_A: NeonPalette.NEON_GREEN,
}
## Left half: [button or -1, shape, fixed name, fixed job]; the right half mirrors it with
## [constant RIGHT]. Shapes: ["c", centre, radius] or ["r", rect, corner radius].
const LEFT := [
	[-1, ["r", Rect2i(14, 0, 18, 6), 2.0], "LT", "Bremse"],
	[JOY_BUTTON_LEFT_SHOULDER, ["r", Rect2i(6, 2, 32, 6), 3.0], "", ""],
	[JOY_BUTTON_BACK, ["r", Rect2i(24, 8, 6, 3), 1.0], "", ""],
	[JOY_BUTTON_LEFT_STICK, ["c", Vector2(36.5, 24.5), 9.0], "", ""],
	[JOY_BUTTON_DPAD_UP, ["r", Rect2i(10, 12, 6, 6), 0.0], "", ""],
	[JOY_BUTTON_DPAD_LEFT, ["r", Rect2i(4, 18, 6, 6), 0.0], "", ""],
	[JOY_BUTTON_DPAD_RIGHT, ["r", Rect2i(16, 18, 6, 6), 0.0], "", ""],
	[JOY_BUTTON_DPAD_DOWN, ["r", Rect2i(10, 24, 6, 6), 0.0], "", ""],
	[-1, ["r", Rect2i(21, 38, 27, 27), 3.0], "Pad", "Steam Input"],
	[JOY_BUTTON_PADDLE2, ["r", Rect2i(14, 94, 10, 4), 1.0], "", ""],
	[JOY_BUTTON_PADDLE4, ["r", Rect2i(27, 94, 10, 4), 1.0], "", ""],
]
## Right half: button and fixed texts per row of [constant LEFT]; null shapes mirror the
## left one, the face buttons have their own.
const RIGHT := [
	[-1, null, "RT", "Gas"],
	[JOY_BUTTON_RIGHT_SHOULDER, null, "", ""],
	[JOY_BUTTON_START, null, "", ""],
	[JOY_BUTTON_RIGHT_STICK, null, "", ""],
	[JOY_BUTTON_Y, ["c", Vector2(225.5, 14.5), 4.0], "", ""],
	[JOY_BUTTON_X, ["c", Vector2(218.5, 21.5), 4.0], "", ""],
	[JOY_BUTTON_B, ["c", Vector2(232.5, 21.5), 4.0], "", ""],
	[JOY_BUTTON_A, ["c", Vector2(225.5, 28.5), 4.0], "", ""],
	[-1, null, "Pad", "Maus (Steam Input)"],
	[JOY_BUTTON_PADDLE1, null, "", ""],
	[JOY_BUTTON_PADDLE3, null, "", ""],
]
const BODY_RECT := Rect2i(0, 5, 240, 87)
const SCREEN := Rect2i(58, 13, 124, 71)

const OUTLINE := NeonPalette.SIGN_PANEL
static var _body_tones: Array[Color] = [
	NeonPalette.METAL, NeonPalette.METAL.lightened(0.3), NeonPalette.METAL_DARK
]
static var _part_tones: Array[Color] = [
	NeonPalette.STONE, NeonPalette.METAL.lightened(0.15), NeonPalette.METAL_DARK
]
const DARK: Array[Color] = [NeonPalette.METAL_DARK, NeonPalette.STONE, NeonPalette.SIGN_PANEL]
const WELL: Array[Color] = [NeonPalette.METAL_DARK, NeonPalette.SIGN_PANEL, NeonPalette.STONE]
static var _pad_tones: Array[Color] = [
	NeonPalette.STONE, NeonPalette.METAL_DARK, NeonPalette.METAL.lightened(0.1)
]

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


## Triggers and shoulders behind the body, then the body.
static func _paint_shell(art: DeckRaster, spots: Array[Dictionary]) -> void:
	for spot: Dictionary in spots:
		var box: Rect2i = spot["box"]
		if box.position.y <= 4:
			art.paint(spot["mask"], box, DARK if spot["button"] < 0 else _part_tones, OUTLINE)
	var body := art.new_mask()
	art.round_rect(body, BODY_RECT, 13.0)
	art.paint(body, BODY_RECT, _body_tones, OUTLINE, 0.3)


static func _paint_parts(art: DeckRaster, spots: Array[Dictionary]) -> void:
	var cross := art.new_mask()
	art.round_rect(cross, Rect2i(4, 18, 18, 6), 1.0)
	art.round_rect(cross, Rect2i(10, 12, 6, 18), 1.0)
	art.paint(cross, Rect2i(4, 12, 18, 18), DARK, OUTLINE)
	for left: bool in [true, false]:
		_paint_decor(art, left)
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
		elif FACE_COLORS.has(button):
			var face: Color = FACE_COLORS[button]
			var tones: Array[Color] = [face.darkened(0.55), face.darkened(0.3), face.darkened(0.7)]
			art.paint(mask, box, tones, OUTLINE)
		elif box.position.y > 4:
			art.paint(mask, box, DARK if box.size.y < 4 else _part_tones, OUTLINE)


static func _paint_stick(art: DeckRaster, well: BitMap, box: Rect2i, centre: Vector2) -> void:
	art.paint(well, box, WELL, OUTLINE)
	var cap := art.new_mask()
	art.paint(cap, art.circle(cap, centre - Vector2(0.0, 0.5), 6.0), _part_tones, OUTLINE)
	var dish := art.new_mask()
	var dish_colors: Array[Color] = [_part_tones[2], _part_tones[2], _part_tones[0]]
	art.paint(dish, art.circle(dish, centre, 3.0), dish_colors, Color(0, 0, 0, 0))


## STEAM or "…" button below the trackpad and the speaker grill under it.
static func _paint_decor(art: DeckRaster, left: bool) -> void:
	var button := Rect2i(33, 68, 13, 5)
	if not left:
		button.position.x = SIZE.x - button.position.x - button.size.x
	var mask := art.new_mask()
	art.paint(mask, art.round_rect(mask, button, 2.0), DARK, OUTLINE)
	var mid := button.position + Vector2i(button.size.x / 2, 2)
	for dx: int in [-3, -1, 1, 3] if left else [-2, 0, 2]:
		art.put(mid + Vector2i(dx, 0), NeonPalette.METAL)
	for row: int in 3:
		for x: int in range(button.position.x, button.end.x):
			art.put(Vector2i(x, 77 + row * 2), NeonPalette.METAL_DARK)


static func _paint_trackpad(art: DeckRaster, mask: BitMap, box: Rect2i) -> void:
	art.paint(mask, box, _pad_tones, OUTLINE)
	for y: int in range(box.position.y + 3, box.end.y - 2, 3):
		for x: int in range(box.position.x + 3, box.end.x - 2, 3):
			art.put(Vector2i(x, y), NeonPalette.SIDEWALK)
