class_name DeckScreen
extends RefCounted
## The Deck's screen in the controls tab picture ([DeckArt]): dark glass with a soft diagonal
## sheen and a fine dither, in a black bezel.


static func paint(art: DeckRaster, screen: Rect2i) -> void:
	var bezel := art.new_mask()
	var colors: Array[Color] = [
		NeonPalette.SIGN_PANEL, NeonPalette.WINDOW_DARK, NeonPalette.SIGN_PANEL
	]
	art.paint(bezel, art.round_rect(bezel, screen.grow(5), 4.0), colors, NeonPalette.SIGN_PANEL)
	var glass := NeonPalette.STONE.darkened(0.15)
	for y: int in range(screen.position.y, screen.end.y):
		for x: int in range(screen.position.x, screen.end.x):
			var local := Vector2i(x, y) - screen.position
			var band := absi((local.x + local.y * 2) - 70)
			var tone := glass.lerp(NeonPalette.METAL, clampf(1.0 - band / 40.0, 0.0, 1.0) * 0.35)
			if (x + y * 3) % 7 == 0:
				tone = tone.darkened(0.12)
			art.put(Vector2i(x, y), tone)
