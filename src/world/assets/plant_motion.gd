class_name PlantMotion
extends Node
## Wind and touch for all plants: sets the global shader
## parameters plant_wind and plant_touch_0..7 (declared in project.godot).
## Touchers (player, NPCs, cars) register with [method register] and
## unregister with [method unregister]; after unregistering the radius springs back
## over 0.6 s. Not an autoload – this node hangs as a child of the world.

## At most eight touchers at the same time.
const MAX_TOUCHERS: int = 8
## Spring-back time after unregistering in seconds.
const SPRING_BACK_S: float = 0.6
## Name of the global wind parameter.
const WIND_PARAM := &"plant_wind"

## Wind direction in the world XZ plane.
@export var wind_direction: Vector2 = Vector2(1.0, 0.3)
## Wind strength 0..1.
@export_range(0.0, 1.0) var wind_strength: float = 0.4
## Gust tempo (speed of the waves through the world).
@export var gust_speed: float = 1.3

var _bodies: Array[Node3D] = []
var _radii: Array[float] = []
var _trails: Array[Vector4] = []


func _ready() -> void:
	_init_trails()


## Creates the trail buffer (idempotent, callable from tests without _ready).
func _init_trails() -> void:
	while _trails.size() < MAX_TOUCHERS:
		_trails.append(Vector4.ZERO)


## Registers a body with an effect radius; excess registrations are ignored.
func register(body: Node3D, radius: float = 0.5) -> void:
	if body in _bodies or _bodies.size() >= MAX_TOUCHERS:
		return
	_bodies.append(body)
	_radii.append(radius)


## Unregisters a body; its radius then springs back.
func unregister(body: Node3D) -> void:
	var i: int = _bodies.find(body)
	if i >= 0:
		_bodies.remove_at(i)
		_radii.remove_at(i)


## Number of registered touchers.
func toucher_count() -> int:
	return _bodies.size()


## World position of the body; outside the tree (tests) the local position.
static func _body_position(body: Node3D) -> Vector3:
	if body.is_inside_tree():
		return body.global_position
	return body.position


## Smoothed trail of toucher [i] (mirror of the global shader parameters, testable).
func trail(i: int) -> Vector4:
	return _trails[i]


## Sets wind and toucher parameters; the trails follow the bodies with a delay.
func _process(delta: float) -> void:
	_init_trails()
	RenderingServer.global_shader_parameter_set(
		WIND_PARAM, Vector4(wind_direction.x, wind_direction.y, wind_strength, gust_speed)
	)
	var k: float = clampf(delta / SPRING_BACK_S * 4.0, 0.0, 1.0)
	for i: int in MAX_TOUCHERS:
		var target := Vector4(_trails[i].x, _trails[i].y, _trails[i].z, 0.0)
		if i < _bodies.size() and is_instance_valid(_bodies[i]):
			var p: Vector3 = _body_position(_bodies[i])
			target = Vector4(p.x, p.y, p.z, _radii[i])
		_trails[i] = _trails[i].lerp(target, k)
		RenderingServer.global_shader_parameter_set(StringName("plant_touch_%d" % i), _trails[i])
