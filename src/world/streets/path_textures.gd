class_name PathTextures
extends RefCounted
## Pixel patterns of the car-free paths, generated in code like
## [RoadTextures]: pebbles for the gravel path, soil with roots and leaves for the
## forest path. Nivo City style: dark base surface with single glowing
## grains (own emission texture, black otherwise). Filter "nearest",
## world triplanar UV, tiling seamlessly.

## Tile size in pixels and in meters (8 px per m like the sidewalk).
const SIZE: int = 16
const METERS: float = 2.0
## Gravel: share of light/dark pebbles and glowing splinters.
const PEBBLE_SHARE: float = 0.22
const GRAVEL_GLOW_SHARE: float = 0.012
## Soil: root strands per tile, share of leaves, glowing spores.
const ROOTS: int = 3
const LEAF_SHARE: float = 0.08
const FOREST_GLOW_SHARE: float = 0.008


## [albedo, emission] of the gravel.
static func gravel(rng: RandomNumberGenerator) -> Array[Image]:
	var base := NeonPalette.PATH_GRAVEL
	var img := _filled(base)
	var glow := _filled(Color.BLACK)
	for y in SIZE:
		for x in SIZE:
			var roll := rng.randf()
			if roll < GRAVEL_GLOW_SHARE:
				img.set_pixel(x, y, NeonPalette.PATH_GLOW_GRAVEL)
				glow.set_pixel(x, y, NeonPalette.PATH_GLOW_GRAVEL)
			elif roll < PEBBLE_SHARE * 0.5:
				_pebble(img, x, y, base.lightened(0.18), rng)
			elif roll < PEBBLE_SHARE:
				img.set_pixel(x, y, base.darkened(0.35))
	return [img, glow]


## [albedo, emission] of the forest floor.
static func forest(rng: RandomNumberGenerator) -> Array[Image]:
	var base := NeonPalette.PATH_FOREST
	var img := _filled(base)
	var glow := _filled(Color.BLACK)
	for y in SIZE:
		for x in SIZE:
			if rng.randf() < 0.3:
				img.set_pixel(
					x, y, base.darkened(0.2) if rng.randf() < 0.5 else base.lightened(0.06)
				)
	for _r in ROOTS:
		_root(img, base.darkened(0.45), rng)
	for y in SIZE:
		for x in SIZE:
			var roll := rng.randf()
			if roll < FOREST_GLOW_SHARE:
				img.set_pixel(x, y, NeonPalette.PATH_GLOW_FOREST)
				glow.set_pixel(x, y, NeonPalette.PATH_GLOW_FOREST)
			elif roll < LEAF_SHARE:
				var leaf := (
					NeonPalette.LEAF_AUTUMN_DARK
					if rng.randf() < 0.5
					else NeonPalette.LEAF_NEON_LIGHT
				)
				img.set_pixel(x, y, leaf)
	return [img, glow]


## World material from [albedo, emission]. The emission mask is not used
## (yet): with world triplanar UV the whole surface glowed in Godot 4.7
## (open issue). The grains carry the neon color in the albedo.
static func material(images: Array[Image]) -> StandardMaterial3D:
	return RoadTextures.world_material(ImageTexture.create_from_image(images[0]), METERS)


static func _filled(color: Color) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


## Pebbles of 1–3 pixels, seamless across the tile edge.
static func _pebble(img: Image, x: int, y: int, color: Color, rng: RandomNumberGenerator) -> void:
	img.set_pixel(x, y, color)
	if rng.randf() < 0.5:
		img.set_pixel((x + 1) % SIZE, y, color)
	if rng.randf() < 0.3:
		img.set_pixel(x, (y + 1) % SIZE, color.darkened(0.15))


## Root: short, slanted pixel strand with kinks.
static func _root(img: Image, color: Color, rng: RandomNumberGenerator) -> void:
	var x := rng.randi_range(0, SIZE - 1)
	var y := rng.randi_range(0, SIZE - 1)
	var dx := 1 if rng.randf() < 0.5 else -1
	for _k in rng.randi_range(5, 9):
		img.set_pixel(x, y, color)
		x = posmod(x + dx, SIZE)
		if rng.randf() < 0.4:
			y = posmod(y + 1, SIZE)
