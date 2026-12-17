class_name BuildDaylight
extends RefCounted
## "Tag / Nacht" of the map editor: a bright, even working light over the night scene so
## terrain and blocks are easy to read. Only touches the editor's environment; leaving
## the editor (play, preview) switches it off again.

const AMBIENT_ENERGY := 2.6
const EXPOSURE_GAIN := 1.5

var env: Environment
var on := false

var _ambient_energy := 0.0
var _ambient_color := Color.BLACK
var _ambient_source := Environment.AMBIENT_SOURCE_COLOR
var _exposure := 1.0


func toggle() -> void:
	set_on(not on)


func set_on(value: bool) -> void:
	if env == null or value == on:
		return
	on = value
	if on:
		_ambient_energy = env.ambient_light_energy
		_ambient_color = env.ambient_light_color
		_ambient_source = env.ambient_light_source
		_exposure = env.tonemap_exposure
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = NeonPalette.MOON
		env.ambient_light_energy = AMBIENT_ENERGY
		env.tonemap_exposure = _exposure * EXPOSURE_GAIN
		return
	env.ambient_light_source = _ambient_source
	env.ambient_light_color = _ambient_color
	env.ambient_light_energy = _ambient_energy
	env.tonemap_exposure = _exposure
