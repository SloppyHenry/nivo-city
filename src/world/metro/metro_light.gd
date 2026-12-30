class_name MetroLight
extends RefCounted
## Light below the ground: the figure's camera gets an environment of its own that fades from
## the night outside to the even light of the station; moonlight, city, rain and snow go off.

## Depth of the figure below the street at which the fade begins and ends (m).
const FROM := 0.6
const TO := 4.0
const AMBIENT := 0.26
## The same for figures and trains in the tunnels.
const TUNNEL := 0.1
## The light of a station begins to fade this far before its openings and is gone this far
## behind them (m); the shader of the tunnels does the same.
const INWARDS := 3.0
const SPILL := 17.0
## So far below [constant TO] the stations alone hold their light (m).
const SETTLED := 0.8
## Long rows of lamps close to the camera: less glow than in the city, else it veils the walls.
const GLOW := 0.5
const GLOW_FROM := 0.7

var _scene: Node3D
var _outside: WorldEnvironment
var _env: Environment = null
var _cam: Camera3D = null
var _suns: Dictionary[DirectionalLight3D, float] = {}
var _hidden: Array[Node3D] = []


func setup(scene: Node3D) -> void:
	_scene = scene
	_outside = scene.get_node_or_null("NightEnvironment") as WorldEnvironment


## Share of the light of a station [param beyond] m behind its opening (negative: inside).
static func share(beyond: float) -> float:
	var t := clampf((SPILL - beyond) / (SPILL + INWARDS), 0.0, 1.0)
	return t * t


## Whether the light no longer follows the depth: from then on the stations hold their own.
static func is_steady(depth: float) -> bool:
	return depth >= TO


## [param depth] of the figure below the street; [param sealed]: the street cannot be seen;
## [param riding]: 0..1, how much the light of a car counts, which is as bright as a station.
func update(cam: Camera3D, depth: float, sealed: bool, riding := 0.0) -> void:
	var f := smoothstep(FROM, TO, depth)
	if f <= 0.0 or cam == null or _outside == null:
		clear()
		return
	if not is_same(cam, _cam) or _env == null:
		clear()
		_cam = cam
		_env = _outside.environment.duplicate() as Environment
		cam.environment = _env
		for l: Node in _scene.find_children("*", "DirectionalLight3D", true, false):
			_suns[l as DirectionalLight3D] = (l as DirectionalLight3D).light_energy
	var out := _outside.environment
	_env.ambient_light_color = out.ambient_light_color.lerp(NeonPalette.LAMP_SOFT, f)
	var own := lerpf(AMBIENT, lerpf(TUNNEL, AMBIENT, riding), smoothstep(TO, TO + SETTLED, depth))
	_env.ambient_light_energy = lerpf(out.ambient_light_energy, own, f)
	_env.glow_intensity = out.glow_intensity * lerpf(1.0, GLOW, f)
	_env.glow_hdr_threshold = lerpf(out.glow_hdr_threshold, GLOW_FROM, f)
	_env.fog_density = out.fog_density * (1.0 - f)
	_env.volumetric_fog_density = out.volumetric_fog_density * (1.0 - f)
	for l: DirectionalLight3D in _suns:
		if is_instance_valid(l):
			l.light_energy = _suns[l] * (1.0 - f)
	_hide_city(sealed)


## Everything as it is on the street.
func clear() -> void:
	if _env == null:
		return
	if is_instance_valid(_cam):
		_cam.environment = null
	for l: DirectionalLight3D in _suns:
		if is_instance_valid(l):
			l.light_energy = _suns[l]
	_suns.clear()
	_env = null
	_cam = null
	_hide_city(false)


func is_city_hidden() -> bool:
	return not _hidden.is_empty()


func _hide_city(on: bool) -> void:
	if on == is_city_hidden():
		return
	if not on:
		for n: Node3D in _hidden:
			if is_instance_valid(n):
				n.visible = true
		_hidden.clear()
		return
	var nodes: Array[Node] = _scene.get_children()
	nodes.append_array(_outside.find_children("*", "WeatherPrecipitation", true, false))
	for n: Node in nodes:
		var n3 := n as Node3D
		if n3 != null and n3.visible and not _stays(n3):
			n3.visible = false
			_hidden.append(n3)


static func _stays(n: Node3D) -> bool:
	return (
		n is Light3D
		or n is Camera3D
		or n is MetroWorld
		or n is RemotePlayers
		or n is AvatarController
		or n is InteriorStreamer
	)
