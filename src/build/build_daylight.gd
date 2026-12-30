class_name BuildDaylight
extends RefCounted
## "Arbeitslicht / Spiellicht" of the map editor. The working light is neutral and even at
## any hour and in any weather: the build camera gets an [Environment] of its own (it wins
## over the game's night one, which is never touched), a sun for the lit surfaces, and the
## unlit ground shaders get more gain. Leaving the editor switches all of it off again.

## Light for the lit surfaces (roads, sidewalks, houses). Much more sun than ambient, so
## walls in the sun and in the shade differ and houses keep their form.
const EXPOSURE := 0.6
const AMBIENT_ENERGY := 0.45
const SUN_ENERGY := 2.1
const SUN_ANGLES := Vector3(-55.0, -130.0, 0.0)
const WHITE := 4.0
## The ground colors are night colors, about ten times darker than by day, the facades are
## not. More light alone would burn out the facades, so a curve (display value in → out)
## lifts the ground tones and leaves the facades their contrast; it pales colors a little,
## hence the extra saturation.
const LIFT: PackedVector2Array = [
	Vector2(0.0, 0.0),
	Vector2(0.04, 0.17),
	Vector2(0.09, 0.31),
	Vector2(0.17, 0.41),
	Vector2(0.3, 0.48),
	Vector2(0.65, 0.71),
	Vector2(1.0, 0.98),
]
const SATURATION := 1.3
## Unlit shaders: gain of terrain and water (game: 2.6 and 1.4). The tone curve lifts the
## terrain further, so it needs a little less here.
const TERRAIN_GAIN := 2.4
## Height lightens the terrain and washes out grass, field, forest and wasteland.
const TERRAIN_VIVID := 1.7
const WATER_GAIN := 2.4
## Glow of the street lines from far away (game: 1.4).
const LINE_GLOW := 0.35

## The choice of the user; stays while maps are loaded and after play tests.
static var work_light := true

## The working light shows right now.
var on := false

var _cam: Camera3D
var _env: Environment
var _sun: DirectionalLight3D
var _tweaks := ShaderTweaks.new()


## [param cam] is the build camera, [param scene] the 3D scene that holds the sun.
func setup(cam: Camera3D, scene: Node3D) -> void:
	_cam = cam
	_env = make_environment()
	_sun = _make_sun()
	scene.add_child(_sun)


## Ground shaders of the editor: terrain, underground view, water and grid.
func add_ground(view: TerrainView, water: WaterView, visuals: BuildVisuals) -> void:
	for mat: ShaderMaterial in view.materials():
		_tweaks.add(mat, &"gain", TERRAIN_GAIN)
		_tweaks.add(mat, &"vivid", TERRAIN_VIVID)
	for mat: ShaderMaterial in view.sea_materials():
		_tweaks.add(mat, &"gain", WATER_GAIN)
	if water != null:
		for mat: ShaderMaterial in water.materials():
			_tweaks.add(mat, &"gain", WATER_GAIN)
	for mat: ShaderMaterial in visuals.far_streets.materials():
		_tweaks.add(mat, &"energy", LINE_GLOW)
	var grid := visuals.overlay.material_override as ShaderMaterial
	_tweaks.add(grid, &"grid_color", NeonPalette.NIGHT_SKY)
	_tweaks.add(grid, &"grid_alpha", 0.5)


## Switches between working light and game light; returns the status text.
func toggle() -> String:
	work_light = not work_light
	set_on(work_light)
	return "Arbeitslicht an." if work_light else "Spiellicht: So sieht die Karte im Spiel aus."


func set_on(value: bool) -> void:
	if _cam == null or value == on:
		return
	on = value
	_cam.environment = _env if on else null
	_sun.visible = on
	_tweaks.apply(on)


static func make_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NeonPalette.SIDEWALK.lightened(0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.SNOW
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	env.tonemap_exposure = EXPOSURE
	env.tonemap_white = WHITE
	env.adjustment_enabled = true
	env.adjustment_saturation = SATURATION
	env.adjustment_color_correction = lift_curve()
	return env


## Tone curve through the points of [constant LIFT].
static func lift_curve() -> Texture2D:
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for p: Vector2 in LIFT:
		offsets.append(p.x)
		colors.append(Color(p.y, p.y, p.y))
	var gradient := Gradient.new()
	gradient.offsets = offsets
	gradient.colors = colors
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	tex.width = 1024
	return tex


static func _make_sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Arbeitslicht"
	sun.light_color = NeonPalette.SNOW
	sun.light_energy = SUN_ENERGY
	sun.light_specular = 0.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.rotation_degrees = SUN_ANGLES
	sun.visible = false
	return sun
