class_name Citizen
extends Node3D
## Eine Person in der Stadt: verbindet Gehirn (Logik) und Körper (Anzeige).
##
## Der Körper ist ein Kind, das Gehirn ein RefCounted. Der Fortschritt steckt
## in [method advance], damit Tests ihn ohne Frames antreiben können.

## Drehgeschwindigkeit der Person in rad/s.
const TURN_SPEED: float = 10.0
## Geschwindigkeit, mit der die Person über den Bordstein gehoben wird.
const LIFT_SPEED: float = 4.0
## Zustand des Gehirns beim Überqueren einer Straße.
const STATE_CROSS: StringName = &"cross"
## Höhe der Hand für den Leinenanfang; x folgt CitizenParts.ARM_OFFSET_X.
const HAND_HEIGHT: float = 0.65

## Das Gehirn dieser Person (Logik, kein Node).
var brain: CitizenBrain
## Der sichtbare Körper als Kind.
var body: CitizenBody
## Das Profil dieser Person.
var profile: CitizenProfile
## Das Hündchen an der Leine, falls das Profil einen Hund hat.
var dog: Dog = null
## Gehweghöhe, auf der die Person außerhalb von Straßen steht.
var sidewalk_y: float = 0.18
## Aktuelle Höhe der Person über dem Boden.
var _ground_y: float = 0.0


## Baut Gehirn und Körper und startet die Person auf [start_node].
## Sieben Parameter sind hier ausnahmsweise erlaubt.
func setup(
	p_profile: CitizenProfile,
	graph: SidewalkGraph,
	traffic: TrafficLightController,
	rng: RandomNumberGenerator,
	id: int,
	start_node: int,
	p_sidewalk_y: float
) -> void:
	profile = p_profile
	sidewalk_y = p_sidewalk_y
	body = CitizenBody.new()
	add_child(body)
	body.setup(profile)
	brain = CitizenBrain.new()
	brain.setup(graph, traffic, rng, id, profile.walk_speed, start_node)
	_ground_y = sidewalk_y
	_apply_position()
	rotation.y = atan2(brain.heading.x, brain.heading.y)
	if profile.has_dog:
		dog = Dog.new()
		add_child(dog)
		dog.setup(profile, brain.position, brain.heading)


## Läuft die Person mit der Framezeit.
func _process(delta: float) -> void:
	advance(delta)


## Fortschritt: Gehirn, Bodenhebung, Drehung und Körperanimation.
func advance(delta: float) -> void:
	var before: Vector2 = brain.position
	brain.update(delta)
	var moved: float = before.distance_to(brain.position)
	var ziel: float = 0.0
	if brain.machine.current_name != STATE_CROSS:
		ziel = sidewalk_y
	_ground_y = move_toward(_ground_y, ziel, LIFT_SPEED * delta)
	_apply_position()
	rotation.y = lerp_angle(
		rotation.y,
		atan2(brain.heading.x, brain.heading.y),
		minf(1.0, TURN_SPEED * delta)
	)
	body.animate(delta, moved, brain.moving)
	if dog != null:
		var speed: float = profile.walk_speed if brain.moving else 0.0
		dog.advance(delta, brain.position, brain.heading, speed, _ground_y, hand_world())


## Weltposition der Hand, von der die Leine startet.
func hand_world() -> Vector3:
	var local: Vector3 = Vector3(CitizenParts.ARM_OFFSET_X, HAND_HEIGHT, 0.0)
	return position + Basis(Vector3.UP, rotation.y) * local * profile.height_scale


## Setzt die Node-Position aus Gehirnposition und Bodenhöhe.
func _apply_position() -> void:
	position = Vector3(brain.position.x, _ground_y, brain.position.y)
