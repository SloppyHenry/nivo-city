class_name RoadTextures
extends RefCounted
## Generates small pixel textures in code (filter "nearest"), so no
## third-party assets are needed. Materials use world-space triplanar UV, so
## the tiles repeat seamlessly across mesh boundaries.

const ASPHALT_SIZE: int = 32
const ASPHALT_SPECKLE: float = 0.18
const ASPHALT_LIGHT: float = 0.08
const ASPHALT_DARK: float = 0.15
const TILE_SIZE: int = 32
const TILE_SEED: int = 4711
const TILE_SPECKLE: float = 0.18
const TILE_LIGHT: float = 0.06
const TILE_DARK: float = 0.08
const JOINT_MIX: float = 0.35
## Eine Textur-Kachel in Metern.
const ASPHALT_METERS: float = 2.3
const TILE_METERS: float = 4.0
const ROUGHNESS: float = 0.95


## Asphalt with a soft speckle (light and dark pixels).
static func asphalt_texture(rng: RandomNumberGenerator) -> ImageTexture:
	var img := Image.create(ASPHALT_SIZE, ASPHALT_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.ASPHALT)
	for y in ASPHALT_SIZE:
		for x in ASPHALT_SIZE:
			var roll: float = rng.randf()
			var farbe: Color = NeonPalette.ASPHALT
			if roll < ASPHALT_SPECKLE * 0.5:
				farbe = NeonPalette.ASPHALT.lightened(ASPHALT_LIGHT)
			elif roll < ASPHALT_SPECKLE:
				farbe = NeonPalette.ASPHALT.darkened(ASPHALT_DARK)
			img.set_pixel(x, y, farbe)
	return ImageTexture.create_from_image(img)


## Sidewalk concrete with a soft speckle and faint violet joints at the edges.
static func tile_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = TILE_SEED
	var base: Color = NeonPalette.SIDEWALK
	var joint: Color = base.lerp(NeonPalette.SIDEWALK_JOINT, JOINT_MIX)
	var img := Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	for y in TILE_SIZE:
		for x in TILE_SIZE:
			var roll: float = rng.randf()
			var farbe: Color = base
			if roll < TILE_SPECKLE * 0.55:
				farbe = base.lightened(TILE_LIGHT)
			elif roll < TILE_SPECKLE:
				farbe = base.darkened(TILE_DARK)
			if x == 0 or y == 0:
				farbe = joint
			img.set_pixel(x, y, farbe)
	return ImageTexture.create_from_image(img)


## World material with triplanar UV; [meters] is the size of one texture tile.
static func world_material(texture: Texture2D, meters: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE / meters
	mat.roughness = ROUGHNESS
	return mat


## Asphalt material with random speckle.
static func asphalt_material(rng: RandomNumberGenerator) -> StandardMaterial3D:
	return world_material(asphalt_texture(rng), ASPHALT_METERS)


## Material for the sidewalk slabs.
static func tile_material() -> StandardMaterial3D:
	return world_material(tile_texture(), TILE_METERS)


## Single-color material; [unshaded] takes markings out of the lighting.
static func flat_material(color: Color, unshaded: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = ROUGHNESS
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat
