class_name DeckScreen
extends RefCounted
## The Deck's screen in the controls tab picture ([DeckArt]): a small night skyline of the
## city with lit windows, a neon sign and the moon.

## Buildings from the left: [width, height] in pixels.
const SKYLINE := [[5, 12], [4, 18], [6, 9], [3, 22], [5, 14], [6, 8], [4, 20], [5, 11], [3, 16]]


static func paint(art: DeckRaster, screen: Rect2i) -> void:
	var bezel := art.new_mask()
	var colors: Array[Color] = [NeonPalette.SIGN_PANEL, NeonPalette.ASPHALT, NeonPalette.SIGN_PANEL]
	art.paint(bezel, art.round_rect(bezel, screen.grow(3), 3.0), colors, NeonPalette.SIGN_PANEL)
	for y: int in range(screen.position.y, screen.end.y):
		var t := float(y - screen.position.y) / float(screen.size.y)
		var sky := NeonPalette.NIGHT_SKY.lerp(NeonPalette.HORIZON_GLOW, t * t)
		for x: int in range(screen.position.x, screen.end.x):
			art.put(Vector2i(x, y), sky)
	_moon(art, screen.position + Vector2i(screen.size.x - 10, 4))
	var x := screen.position.x + 1
	var ground := screen.end.y - 2
	for i: int in SKYLINE.size():
		var spec: Array = SKYLINE[i]
		_building(art, Rect2i(x, ground - int(spec[1]), int(spec[0]), int(spec[1])), i)
		x += int(spec[0]) + 1 + (i % 2)
	for gx: int in range(screen.position.x, screen.end.x):
		art.put(Vector2i(gx, ground), NeonPalette.NEON_VIOLET)
		art.put(Vector2i(gx, ground + 1), NeonPalette.ASPHALT)


static func _moon(art: DeckRaster, at: Vector2i) -> void:
	for p: Vector2i in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2)]:
		art.put(at + p, NeonPalette.MOON)
	for p: Vector2i in [Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3), Vector2i(2, 3)]:
		art.put(at + p, NeonPalette.MOON)


static func _building(art: DeckRaster, rect: Rect2i, index: int) -> void:
	var wall := NeonPalette.ROOF if index % 2 == 0 else NeonPalette.ASPHALT
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var edge := x == rect.position.x or y == rect.position.y
			art.put(Vector2i(x, y), NeonPalette.CLOUD_RIM if edge else wall)
	for y: int in range(rect.position.y + 2, rect.end.y - 1, 2):
		for x: int in range(rect.position.x + 1, rect.end.x - 1, 2):
			if (x * 7 + y * 3 + index) % 5 < 2:
				art.put(Vector2i(x, y), NeonPalette.WINDOW_WARM)
	if index == 3:
		for y: int in range(rect.position.y + 3, rect.position.y + 9):
			art.put(Vector2i(rect.end.x, y), NeonPalette.NEON_PINK)
