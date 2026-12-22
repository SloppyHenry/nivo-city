class_name SnowTrails
extends Node
## Tracks in the snow, drawn on the GPU into a map of [constant SIZE]² pixels
## ([constant METERS_PER_PX] m each) that follows the camera without shifting: it is anchored in
## world space and repeats, squares of [constant TILE_M] m that come into reach are wiped and
## filled anew ([SnowTrailMap]). Red = how much snow wheels and feet have pushed away: every
## pass adds to it, falling snow takes it back evenly. Green = the ruts of the everyday traffic
## on the lanes ([SnowLaneRuts]), the same for all players. The shaders read both through
## snow_trail_map / snow_trail_rect (weather_snow.gdshaderinc). What players drive is kept
## ([SnowTrackLog]) and drawn again when they come back.
## Cars join the group [constant CARS], walkers [constant FEET].

const CARS := &"snow_trail_cars"
const FEET := &"snow_trail_feet"
const SIZE := 2048
const METERS_PER_PX := 0.125
const TILE_M := 16.0
## Tiles along one edge of the map.
const TILES := 16
const UPDATE_S := 0.05
## Only actors this close to the camera draw; the shaders stop at 110 m.
const REACH_M := 100.0
## Farther than this between two updates is a jump (respawn), not a drive.
const JUMP_M := 8.0
## A rut grows in pieces of this length; half its width for cars and buses.
const PIECE_M := 0.5
const RUT_HALF_M := 0.17
const BUS_RUT_HALF_M := 0.24
## Half track width of a car without model data and distance of the feet from the body centre.
const HALF_TRACK := 0.8
const HALF_STEP := 0.13
const STEP_M := 0.65
## Half length and half width of a footprint.
const FOOT_M := Vector2(0.14, 0.05)
## Share of the snow that one pass of a wheel and one step push away.
const WHEEL_PRESS := 0.32
const FOOT_PRESS := 0.3
## At full snowfall a rut down to the asphalt is filled up again after this many seconds.
const REFILL_S := 240.0
## Below this snow cover the map is cleared.
const CLEAR_COVER := 0.03
## Share of the lane ruts that stays open without and at full snowfall.
const BUSY_CALM := 0.95
const BUSY_SNOWING := 0.6

## Lane network of the city, set by [CityLife]; null without traffic.
static var lanes: LaneNet = null

## Snow cover and snowfall 0..1, set by [WeatherView].
var cover := 0.0
var snowfall := 0.0
var _map := SnowTrailMap.new()
var _ruts := SnowLaneRuts.new()
var _log := SnowTrackLog.new()
## Actor id -> last spot: cars [origin, side, half track], walkers [position, foot].
var _last := {}
var _wait := 0.0
var _veil := 0.0
var _cam_at := Vector2.ZERO


func _ready() -> void:
	add_child(_map)
	RenderingServer.global_shader_parameter_set(&"snow_trail_map", _map.get_texture())


func _exit_tree() -> void:
	lanes = null


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	var dt := UPDATE_S - _wait
	_wait = UPDATE_S
	if cover < CLEAR_COVER:
		_clear()
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	if cam == null:
		return
	_cam_at = Vector2(cam.global_position.x, cam.global_position.z)
	RenderingServer.global_shader_parameter_set(
		&"snow_trail_rect",
		Vector4(
			_cam_at.x, _cam_at.y, SIZE * METERS_PER_PX, lerpf(BUSY_CALM, BUSY_SNOWING, snowfall)
		)
	)
	if _ruts.source != lanes:
		_ruts.index(lanes)
		_map.forget()
	refill(snowfall * dt)
	# Before the fresh pieces: those are in the log as well.
	for tile: Vector2i in _map.follow(_cam_at):
		_map.fill(tile, _ruts.in_tile(tile), _log.in_tile(tile))
	var seen := {}
	for n: Node in get_tree().get_nodes_in_group(CARS):
		_track_car(n as Node3D, seen)
	for n: Node in get_tree().get_nodes_in_group(FEET):
		_track_feet(n as Node3D, seen)
	for id: int in _last.keys():
		if not seen.has(id):
			_last.erase(id)
	_map.flush()


## Lets [param seconds] of full snowfall settle on the tracks.
func refill(seconds: float) -> void:
	_veil += seconds / REFILL_S
	_log.age += seconds / REFILL_S
	# The map holds 8 bits: only whole steps count.
	var steps := floorf(_veil * 255.0)
	if steps >= 1.0:
		_map.veil += steps / 255.0
		_veil -= steps / 255.0


func _clear() -> void:
	if _map.is_blank():
		return
	_last.clear()
	_log.clear()
	_map.forget()


## Whether [param body] marks the snow right now; notes it in [param seen].
func _counts(body: Node3D, seen: Dictionary) -> bool:
	if body == null or not body.is_inside_tree() or not body.is_visible_in_tree():
		return false
	var p := body.global_position
	if Vector2(p.x, p.z).distance_to(_cam_at) > REACH_M or p.y < InteriorStreamer.INSTANCE_Y * 0.5:
		return false
	seen[body.get_instance_id()] = true
	return true


func _track_car(car: Node3D, seen: Dictionary) -> void:
	if not _counts(car, seen):
		return
	var id := car.get_instance_id()
	var at := Vector2(car.global_position.x, car.global_position.z)
	var x := car.global_transform.basis.x
	var side := Vector2(x.x, x.z).normalized()
	var prev: Variant = _last.get(id)
	if prev == null:
		_last[id] = [at, side, _wheels_of(car)]
		return
	var from: Vector2 = prev[0]
	var way := from.distance_to(at)
	if way < PIECE_M:
		return
	var wheels: Vector2 = prev[2]
	if way <= JUMP_M:
		var was: Vector2 = prev[1]
		for s: float in [-wheels.x, wheels.x]:
			var piece := SnowRut.make(
				from + was * s, at + side * s, was, side, wheels.y, WHEEL_PRESS
			)
			_map.add(piece)
			# AI cars only drive where the lane ruts are.
			if not car is Vehicle:
				_log.add(piece)
	prev[0] = at
	prev[1] = side


## Half track width and half rut width (m) of [param car].
static func _wheels_of(car: Node3D) -> Vector2:
	var model := car.get(&"model") as VehicleModels.Model
	if model == null:
		return Vector2(HALF_TRACK, RUT_HALF_M)
	var half := 0.0
	for p: Vector3 in model.rad_pos:
		half = maxf(half, absf(p.x))
	var bus := BusModels.is_bus(model.typ)
	return Vector2(half if half > 0.1 else HALF_TRACK, BUS_RUT_HALF_M if bus else RUT_HALF_M)


func _track_feet(body: Node3D, seen: Dictionary) -> void:
	if not _counts(body, seen):
		return
	var id := body.get_instance_id()
	var at := Vector2(body.global_position.x, body.global_position.z)
	var prev: Variant = _last.get(id)
	if prev == null:
		_last[id] = [at, 1.0]
		return
	var way: Vector2 = at - prev[0]
	if way.length() < STEP_M:
		return
	if way.length() <= JUMP_M:
		var dir := way.normalized()
		var side := Vector2(-dir.y, dir.x)
		var foot := at + side * HALF_STEP * float(prev[1])
		var half := dir * FOOT_M.x
		_map.add(SnowRut.make(foot - half, foot + half, side, side, FOOT_M.y, FOOT_PRESS))
	prev[0] = at
	prev[1] = -float(prev[1])
