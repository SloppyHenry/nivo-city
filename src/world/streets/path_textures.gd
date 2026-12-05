class_name PathTextures
extends RefCounted
## Pixel-Muster der Wege ohne Autos (E3 S2.6), im Code erzeugt wie
## [RoadTextures]: Kies für den Schotterweg, Erde mit Wurzeln und Laub für den
## Waldweg. Nivo-City-Stil: dunkle Grundfläche, darin einzelne leuchtende
## Körnchen (eigene Emissionstextur, sonst schwarz). Filter "nearest",
## Welt-Triplanar-UV, nahtlos kachelnd.

## Kachelgröße in Pixeln und in Metern (8 px je m wie der Gehweg).
const SIZE: int = 16
const METERS: float = 2.0
## Kies: Anteil heller/dunkler Steinchen und leuchtender Splitter.
const PEBBLE_SHARE: float = 0.22
const GRAVEL_GLOW_SHARE: float = 0.012
## Erde: Wurzelzüge je Kachel, Anteil Laub, leuchtende Sporen.
const ROOTS: int = 3
const LEAF_SHARE: float = 0.08
const FOREST_GLOW_SHARE: float = 0.008


## [albedo, emission] des Kieses.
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


## [albedo, emission] des Waldbodens.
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


## Weltmaterial aus [albedo, emission]. Die Emissionsmaske wird (noch) nicht
## genutzt: Mit Welt-Triplanar-UV leuchtete in Godot 4.7 die ganze Fläche
## (OFFENE_PUNKTE). Die Körnchen tragen die Neonfarbe im Albedo.
static func material(images: Array[Image]) -> StandardMaterial3D:
	return RoadTextures.world_material(ImageTexture.create_from_image(images[0]), METERS)


static func _filled(color: Color) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


## Steinchen aus 1–3 Pixeln, nahtlos über den Kachelrand.
static func _pebble(img: Image, x: int, y: int, color: Color, rng: RandomNumberGenerator) -> void:
	img.set_pixel(x, y, color)
	if rng.randf() < 0.5:
		img.set_pixel((x + 1) % SIZE, y, color)
	if rng.randf() < 0.3:
		img.set_pixel(x, (y + 1) % SIZE, color.darkened(0.15))


## Wurzel: kurzer, schräger Pixelzug mit Knicken.
static func _root(img: Image, color: Color, rng: RandomNumberGenerator) -> void:
	var x := rng.randi_range(0, SIZE - 1)
	var y := rng.randi_range(0, SIZE - 1)
	var dx := 1 if rng.randf() < 0.5 else -1
	for _k in rng.randi_range(5, 9):
		img.set_pixel(x, y, color)
		x = posmod(x + dx, SIZE)
		if rng.randf() < 0.4:
			y = posmod(y + 1, SIZE)
