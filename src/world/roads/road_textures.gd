class_name RoadTextures
extends RefCounted
## Generates small pixel textures in code (filter "nearest"), so no
## third-party assets are needed. Materials use world-space triplanar UV, so
## the tiles repeat seamlessly across mesh boundaries.
##
## Wet look (look reference 3_ingame_look): asphalt, sidewalk and plaza use
## [constant WET_SHADER] with puddles; the slabs are long stones in a running
## bond with dark joints, each stone slightly different in brightness.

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
## Mean color (linear) of the asphalt patterns, printed by tools/dev/bilder/ground_atlas.py.
const PATTERN_MEAN := Vector3(0.0822, 0.0717, 0.0709)
const PATTERN_METERS: float = 4.0
## A little lighter than the old asphalt, or patches and cracks would drown in the black.
const PATTERN_LIGHT: float = 1.6
## Eine Textur-Kachel in Metern.
const ASPHALT_METERS: float = 2.3
const TILE_METERS: float = 4.0
const ROUGHNESS: float = 0.95
const WET_SHADER: Shader = preload("res://assets/shaders/wet_ground.gdshader")
const ASPHALT_SHADER: Shader = preload("res://assets/shaders/wet_asphalt.gdshader")
const SNOW_SHADER: Shader = preload("res://assets/shaders/snow_overlay.gdshader")
static var _snow_pass: ShaderMaterial
## Sidewalk slabs: texture px per meter, stone size in px (1.0 x 0.5 m),
## brightness spread per stone and joint width in px.
const SLAB_TEXTURE: int = 64
const SLAB_W: int = 16
const SLAB_H: int = 8
const SLAB_SPREAD: float = 0.09
const SLAB_SPECKLE: float = 0.12
const SLAB_METERS: float = 4.0
const SLAB_SEED: int = 4711
## Puddle noise: texture size, noise frequency and seed.
const PUDDLE_SIZE: int = 128
const PUDDLE_FREQUENCY: float = 0.035
const PUDDLE_SEED: int = 99
## Gloss per surface: asphalt is wetter than the slightly porous slabs.
const CURB_ROUGHNESS: float = 0.38
const SLAB_ROUGHNESS: float = 0.36
const SLAB_PUDDLE_FROM: float = 0.66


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
	mat.next_pass = snow_pass()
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


## Sidewalk slabs in a running bond: every stone has its own brightness,
## joints are dark (left and top edge of each stone).
static func slab_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = SLAB_SEED
	var img := Image.create(SLAB_TEXTURE, SLAB_TEXTURE, false, Image.FORMAT_RGBA8)
	var rows: int = SLAB_TEXTURE / SLAB_H
	var cols: int = SLAB_TEXTURE / SLAB_W
	for row: int in rows:
		var shift: int = (row % 2) * (SLAB_W / 2)
		for col: int in cols:
			var tone: Color = NeonPalette.SIDEWALK.lightened(rng.randf_range(0.0, SLAB_SPREAD))
			tone = tone.darkened(rng.randf_range(0.0, SLAB_SPREAD))
			_paint_slab(img, rng, Vector2i(col * SLAB_W + shift, row * SLAB_H), tone)
	return ImageTexture.create_from_image(img)


static func _paint_slab(img: Image, rng: RandomNumberGenerator, at: Vector2i, tone: Color) -> void:
	for dy: int in SLAB_H:
		for dx: int in SLAB_W:
			var farbe: Color = tone
			if dx == 0 or dy == 0:
				farbe = NeonPalette.SLAB_JOINT
			elif rng.randf() < SLAB_SPECKLE:
				farbe = (
					tone.lightened(TILE_LIGHT) if rng.randf() < 0.5 else tone.darkened(TILE_DARK)
				)
			img.set_pixel((at.x + dx) % SLAB_TEXTURE, at.y + dy, farbe)


## Soft seamless noise for the puddles (red channel 0..1).
static func puddle_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = PUDDLE_SEED
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = PUDDLE_FREQUENCY
	noise.fractal_octaves = 2
	var img: Image = noise.get_seamless_image(PUDDLE_SIZE, PUDDLE_SIZE)
	return ImageTexture.create_from_image(img)


## Wet ground material ([constant WET_SHADER]); [meters] is the size of one
## albedo tile.
static func wet_material(texture: Texture2D, meters: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WET_SHADER
	mat.set_shader_parameter("albedo_tex", texture)
	mat.set_shader_parameter("puddle_tex", puddle_texture())
	mat.set_shader_parameter("tile_meters", meters)
	return mat


## Wet asphalt with puddles: the asphalt patterns of [TerrainGround], darkened to
## [constant NeonPalette.ASPHALT]; patches and cracks only in some tiles. [param rng] is moved
## on as by [method asphalt_texture], so the textures made after it stay the same.
static func wet_asphalt(rng: RandomNumberGenerator) -> ShaderMaterial:
	for i: int in ASPHALT_SIZE * ASPHALT_SIZE:
		rng.randf()
	var mat := ShaderMaterial.new()
	mat.shader = ASPHALT_SHADER
	var tone := NeonPalette.ASPHALT.srgb_to_linear() * PATTERN_LIGHT
	mat.set_shader_parameter("ground_patterns", TerrainGround.PATTERNS)
	mat.set_shader_parameter("ground_normals", TerrainGround.NORMALS)
	mat.set_shader_parameter("pattern_mean", PATTERN_MEAN)
	mat.set_shader_parameter("pattern_gain", Vector3(tone.r, tone.g, tone.b) / PATTERN_MEAN)
	mat.set_shader_parameter("puddle_tex", puddle_texture())
	mat.set_shader_parameter("tile_meters", PATTERN_METERS)
	return mat


## Wet sidewalk and plaza slabs: a bit rougher, fewer puddles.
static func wet_slabs() -> ShaderMaterial:
	var mat := wet_material(slab_texture(), SLAB_METERS)
	mat.set_shader_parameter("wet_roughness", SLAB_ROUGHNESS)
	mat.set_shader_parameter("puddle_from", SLAB_PUDDLE_FROM)
	return mat


## Curb: light stone with a wet sheen.
static func wet_curb() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.CURB
	mat.roughness = CURB_ROUGHNESS
	mat.next_pass = snow_pass()
	return mat


## Shared snow layer for ground materials without own snow (next_pass).
static func snow_pass() -> ShaderMaterial:
	if _snow_pass == null:
		_snow_pass = ShaderMaterial.new()
		_snow_pass.shader = SNOW_SHADER
	return _snow_pass
