class_name PlantMotion
extends Node
## Wind und Berührung für alle Pflanzen (A2.1): setzt die globalen Shader-
## Parameter plant_wind und plant_touch_0..7 (in project.godot deklariert).
## Berührer (Spieler, NPCs, Autos) melden sich mit [method register] an und
## mit [method unregister] ab; nach dem Abmelden federt der Radius 0.6 s
## lang zurück. Kein Autoload – dieser Knoten hängt als Kind an der Welt.

## Höchstens acht Berührer gleichzeitig.
const MAX_TOUCHERS: int = 8
## Zeit des Rückfederns nach dem Abmelden in Sekunden.
const SPRING_BACK_S: float = 0.6
## Name des globalen Wind-Parameters.
const WIND_PARAM := &"plant_wind"

## Windrichtung in der Welt-XZ-Ebene.
@export var wind_direction: Vector2 = Vector2(1.0, 0.3)
## Windstärke 0..1.
@export_range(0.0, 1.0) var wind_strength: float = 0.4
## Böen-Tempo (Geschwindigkeit der Wellen durch die Welt).
@export var gust_speed: float = 1.3

var _bodies: Array[Node3D] = []
var _radii: Array[float] = []
var _trails: Array[Vector4] = []


func _ready() -> void:
	_init_trails()


## Spuren-Puffer anlegen (idempotent, auch ohne _ready aus Tests aufrufbar).
func _init_trails() -> void:
	while _trails.size() < MAX_TOUCHERS:
		_trails.append(Vector4.ZERO)


## Meldet einen Körper mit Wirkradius an; überzählige Anmeldungen werden ignoriert.
func register(body: Node3D, radius: float = 0.5) -> void:
	if body in _bodies or _bodies.size() >= MAX_TOUCHERS:
		return
	_bodies.append(body)
	_radii.append(radius)


## Meldet einen Körper ab; sein Radius federt danach aus.
func unregister(body: Node3D) -> void:
	var i: int = _bodies.find(body)
	if i >= 0:
		_bodies.remove_at(i)
		_radii.remove_at(i)


## Anzahl der angemeldeten Berührer.
func toucher_count() -> int:
	return _bodies.size()


## Weltposition des Körpers; außerhalb des Baums (Tests) die lokale Position.
static func _body_position(body: Node3D) -> Vector3:
	if body.is_inside_tree():
		return body.global_position
	return body.position


## Geglättete Spur des Berührers [i] (Spiegel der globalen Shader-Parameter, testbar).
func trail(i: int) -> Vector4:
	return _trails[i]


## Setzt Wind- und Berührer-Parameter; die Spuren folgen den Körpern verzögert.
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
