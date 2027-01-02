class_name WeatherView
extends Node
## Shows the weather: samples it a few times per second from the game clock and
## the server's settings ([WeatherSettings], computed in Rust) and drives sky,
## fog, precipitation and the global shader value `weather`
## (x = wetness, y = snow cover, z = wind, w = lightning flash).

const SAMPLE_INTERVAL := 0.25
## Values follow the samples this fast (per second), so steps never show.
const FOLLOW := 0.8
## Streets never dry out: puddles and gloss carry the neon onto the ground, rain adds a little.
const MIN_WET := 0.85
## Cloud threshold of the sky shader for no clouds and full cover.
const CLOUD_CLEAR := 0.72
const CLOUD_FULL := 0.18
## Fog: density factor and share of the view distance at no and at full fog.
const FOG_CLEAR := 0.7
const FOG_FULL := 1.8
const FOG_REACH_FULL := 0.22
## Length of a lightning flash (s); when and where it strikes: [Lightning].
const FLASH_SECONDS := 0.18
## Plant wind at calm and at full storm: strength and gust speed.
const PLANT_CALM := Vector2(0.3, 1.3)
const PLANT_STORM := Vector2(1.0, 3.2)
const GROUP := &"weather_view"
const FORCED_HISTORY := 12.0 * 60.0

## Game seconds of the server clock; unset = 0.
var clock: Callable
## The server's weather settings ([WeatherSettings]); unset = preset.
var settings: Callable
## Debug and pictures: forces a situation (e.g. "gewitter"); empty = off.
## Tools without autoload access set the Engine meta `weather_forced` instead.
static var forced: String = ""
## Current rain 0..1 for citizens (umbrellas) without a reference to this node.
static var rain_now: float = 0.0
## Current falling snow or snow cover 0..1 (the figure shivers in it) without a reference.
static var snow_now: float = 0.0
## Wind now 0..1, for the waves ([WaterChop]).
static var wind_now: float = 0.1

## Current, smoothed values (keys as in [method WeatherSettings.sample]).
var now: Dictionary = WeatherSettings.sample(0.0, {})
var _target: Dictionary = now.duplicate()
var _timer := 0.0
var _flash := 0.0
var _flash_peak := 0.0
var _lightning := Lightning.new()
## Seconds without a clock (menu, tools), so that lightning strikes there too.
var _own_seconds := 0.0
var _env: Environment
var _sky: ShaderMaterial
var _precip: WeatherPrecipitation
var _sound: WeatherSound

## Ambient light and exposure factors under a closed snow cover.
const SNOW_AMBIENT := 0.7
const SNOW_EXPOSURE := 0.85
## Fog share of full snowfall (haze in the distance).
const SNOW_HAZE := 0.55

## Map editor: clear and dry, no fog of its own ([method set_calm]).
const CALM := {
	"lage": "klar",
	"wolken": 0.05,
	"regen": 0.0,
	"schnee": 0.0,
	"wind": 0.1,
	"nebel": 0.0,
	"blitze": 0.0,
	"naesse": 0.0,
	"schneedecke": 0.0,
}

var _calm := false
var _trails := SnowTrails.new()
var _cool := -1.0
var _shelter := SnowShelter.new()
## Waves, drops and sounds of bodies in the water ([WaveField]).
var waves := WaveField.new()
var _caps := SnowCapSwitch.new()


func _ready() -> void:
	add_to_group(GROUP)
	SnowCapQueue.on_demand = true
	SnowCapQueue.wanted = false
	add_child(_trails)
	add_child(_shelter)
	add_child(waves)
	var splash := WaterSplash.new()
	add_child(splash)
	add_child(BoatTrail.new(splash))
	add_child(WaterImpact.new())
	add_child(WaterSounds.new())
	if Engine.has_meta(&"weather_forced"):
		forced = str(Engine.get_meta(&"weather_forced"))
	var world_env := get_parent() as WorldEnvironment
	if world_env != null:
		_env = world_env.environment
		_sky = _env.sky.sky_material as ShaderMaterial
	_precip = WeatherPrecipitation.new()
	add_child(_precip)
	_sound = WeatherSound.new()
	add_child(_sound)


func _exit_tree() -> void:
	SnowCapSwitch.shown = true
	SnowCapQueue.on_demand = false
	SnowCapQueue.wanted = true


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = SAMPLE_INTERVAL
		_target = _sample()
	var k := 1.0 - exp(-FOLLOW * delta)
	for key: String in _target:
		if _target[key] is float:
			now[key] = lerpf(float(now.get(key, 0.0)), float(_target[key]), k)
	now["lage"] = _target["lage"]
	_update_flash(delta)
	_apply()


func _sample() -> Dictionary:
	return CALM.duplicate() if _calm else WeatherSettings.sample(_seconds(), _settings())


## Map editor: [param on] switches to clear, dry weather at once (no rain or snow in the
## way, no fog of its own: the editor sets its view range itself); off jumps back to the
## real weather. Called through the group [constant GROUP].
func set_calm(on: bool) -> void:
	if on == _calm:
		return
	_calm = on
	_target = _sample()
	now = _target.duplicate()
	_flash = 0.0
	_timer = SAMPLE_INTERVAL
	if is_inside_tree() and _precip != null:
		_apply()


## Shows the weather again at once, e.g. when a camera dives or comes up ([UnderwaterWorld]).
func refresh_view() -> void:
	if is_inside_tree() and _precip != null:
		_apply()


## Inside a building or apartment the weather falls silent. Called through the group.
func set_indoors(on: bool) -> void:
	_sound.indoors = on


func _seconds() -> float:
	var s := float(clock.call()) if clock.is_valid() else 0.0
	# A forced situation looks as if it had lasted for hours (wetness, snow cover).
	return s + FORCED_HISTORY if not forced.is_empty() else s


func _settings() -> Dictionary:
	var s: Dictionary = settings.call() if settings.is_valid() else WeatherSettings.preset()
	if forced.is_empty():
		return s
	var out := s.duplicate()
	out["manuell"] = {"lage": forced, "ab": 0.0, "bis": -1.0}
	return out


func _update_flash(delta: float) -> void:
	_flash = maxf(_flash - delta / FLASH_SECONDS, 0.0)
	if not clock.is_valid():
		_own_seconds += delta
	if _calm:
		_lightning.skip()
		return
	if float(now["blitze"]) > 0.001:
		_sound.expect_thunder()
	var ear := _ear()
	for strike: Dictionary in _lightning.advance(_seconds() + _own_seconds, _settings(), ear):
		var bright := float(strike["helligkeit"])
		if bright > _flash * _flash * _flash_peak:
			_flash = 1.0
			_flash_peak = bright
		_sound.thunder(strike)


func _ear() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.ZERO


func _apply() -> void:
	var wet := maxf(float(now["naesse"]), MIN_WET)
	var flash := _flash * _flash * _flash_peak
	RenderingServer.global_shader_parameter_set(
		&"weather", Vector4(wet, float(now["schneedecke"]), float(now["wind"]), flash)
	)
	SnowLayer.show_cover(float(now["schneedecke"]))
	_trails.cover = float(now["schneedecke"])
	_trails.snowfall = float(now["schnee"])
	if snow_now > SnowCapQueue.FIRST_FLAKES:
		SnowCapQueue.wanted = true  # stays on: it may snow again
	SnowCapQueue.pump()
	if is_inside_tree():
		var all := get_tree().get_nodes_in_group.bind(SnowCapSwitch.GROUP)
		_caps.update(float(now["schneedecke"]), all)
	_shelter.weather = maxf(
		float(now["schneedecke"]), maxf(float(now["schnee"]), float(now["regen"]))
	)
	_grade_for_snow(float(now["schneedecke"]))
	var clouds := float(now["wolken"])
	if _sky != null:
		_sky.set_shader_parameter(&"cloud_cover", lerpf(CLOUD_CLEAR, CLOUD_FULL, clouds))
		_sky.set_shader_parameter(&"veil", clouds)
		_sky.set_shader_parameter(&"flash", flash)
		var mode := Sky.PROCESS_MODE_QUALITY if flash > 0.0 else Sky.PROCESS_MODE_INCREMENTAL
		if _env.sky.process_mode != mode:
			_env.sky.process_mode = mode
	if _env != null and _env.fog_enabled and not _calm:
		var graphics: GraphicsSettings = Settings.data.graphics
		# Falling snow hazes the distance like light fog.
		var mist := maxf(float(now["nebel"]), float(now["schnee"]) * SNOW_HAZE)
		var fog := NightEnvironment.fog_amount(graphics.fog) * lerpf(FOG_CLEAR, FOG_FULL, mist)
		_env.fog_density = (
			minf(fog, 1.0) * (UnderwaterWorld.FOG_SHARE if UnderwaterWorld.active else 1.0)
		)
		var reach := lerpf(1.0, FOG_REACH_FULL, mist)
		_env.fog_depth_end = ViewRanges.camera_far(graphics.view_distance) * reach
	rain_now = float(now["regen"])
	snow_now = maxf(float(now["schnee"]), float(now["schneedecke"]))
	var wind := float(now["wind"])
	wind_now = wind
	_precip.visible = not _calm and not UnderwaterWorld.active  # flakes in the air vanish too
	_precip.show_weather(float(now["regen"]), float(now["schnee"]), wind)
	_sound.show_weather(float(now["regen"]), wind)
	_drive_plants(wind)


## Trees and grass bend harder and faster in a storm ([PlantMotion]).
func _drive_plants(wind: float) -> void:
	var plants := get_tree().get_first_node_in_group(&"plant_motion") as PlantMotion
	if plants != null:
		var p := PLANT_CALM.lerp(PLANT_STORM, wind)
		plants.wind_strength = p.x
		plants.gust_speed = p.y


## Snow nights look cold: the color curve and glow tint follow the snow cover
## (rebuilt only when it moved noticeably). Once the snow lies closed, the
## bright ground would light up the whole scene: ambient light and exposure
## go down a little.
func _grade_for_snow(cover: float) -> void:
	var cool := smoothstep(0.1, 0.6, cover)
	if _env == null or absf(cool - _cool) < 0.04:
		return
	_cool = cool
	_env.adjustment_color_correction = WarmGrade.correction_curve(cool)
	_env.glow_map = WarmGrade.glow_tint(cool)
	var closed := smoothstep(0.35, 0.65, cover)
	var night := get_parent() as NightEnvironment
	var look: NightLookConfig = night.look if night != null else NightEnvironment.DEFAULT_LOOK
	_env.ambient_light_energy = look.ambient_energy * lerpf(1.0, SNOW_AMBIENT, closed)
	_env.tonemap_exposure = look.tonemap_exposure * lerpf(1.0, SNOW_EXPOSURE, closed)
	HazeOptions.snow_closed = closed
	HazeOptions.apply_glow(_env, Settings.data.graphics.glow, look)
