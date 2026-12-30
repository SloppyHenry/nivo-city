class_name UnderwaterWorld
extends Node3D
## Everything that exists only while a camera is under water ([UnderwaterHaze]): muffled sound,
## the ground's stones, plants and finds, drifting specks, fish and bubbles, no rain or snow,
## and a softer glow and ground fog. Built on the first dive, idle above water.

## Glow and ground fog under water as a share of the value above (neon must not burn through).
const GLOW_SHARE := 0.25
const FOG_SHARE := 0.0

## True while some camera is under water; [WeatherView] then hides rain and snow and the fog.
static var active := false

var haze: UnderwaterHaze
var sound := UnderwaterSound.new()
var bed: UnderwaterBed
var life: UnderwaterLife
var _env: Environment
var _glow := 0.0
var _on := false


func _ready() -> void:
	top_level = true
	add_child(sound)


## Called every frame by the haze with the water at the camera.
func follow(cam: Camera3D, s: WaterSample, under: bool, delta: float) -> void:
	sound.update(under, delta, false)
	if under != _on:
		_switch(under)
	if not _on:
		return
	global_position = Vector3.ZERO
	if bed.follow(cam.global_position):
		haze.show_pools(bed.reef)
	life.follow(cam, s, haze.diver, delta)


func _switch(on: bool) -> void:
	_on = on
	if on and bed == null:
		bed = UnderwaterBed.new()
		add_child(bed)
		life = UnderwaterLife.new()
		add_child(life)
	if bed != null:
		bed.visible = on
		life.visible = on
	_dim_environment(on)
	active = on
	var weather := get_tree().get_first_node_in_group(WeatherView.GROUP) as WeatherView
	if weather != null:
		weather.refresh_view()


## Lowers the glow under water (ground fog: [WeatherView]); puts the values back exactly on coming up.
func _dim_environment(on: bool) -> void:
	if on:
		var vp := get_viewport()
		_env = vp.world_3d.environment if vp != null and vp.world_3d != null else null
		if _env == null:
			return
		_glow = _env.glow_intensity
		_env.glow_intensity = _glow * GLOW_SHARE
	elif _env != null:
		_env.glow_intensity = _glow
		_env = null


func _exit_tree() -> void:
	if _on:
		_switch(false)
