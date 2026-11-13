class_name Dog
extends Node3D
## Das Hündchen an der Leine: Körper mit Beinpaaren und eine leuchtende
## Leine zur Hand der Person.
##
## Der Hund liegt in Weltkoordinaten (`top_level = true` im [method setup]),
## damit er der Person nicht mit deren Drehung folgt.

## Drehgeschwindigkeit des Hundes in rad/s.
const TURN_SPEED: float = 8.0
## Dicke der Leine in Metern.
const LEASH_THICKNESS: float = 0.03
## Leuchtstärke der Leine als Emissionsenergie.
const LEASH_ENERGY: float = 2.0
## Aufschlag über dem Körper für den Leinenansatz; bleibt bei 0.
const HEAD_OFFSET: float = 0.2
## Unterhalb dieser Strecke gilt der Hund als stehend.
const MOVING_MIN: float = 0.0001
## Rückkehrgeschwindigkeit der Beine in die Ruhehaltung pro Sekunde.
const REST_SPEED: float = 6.0
## Mindestlänge, damit die Leine ausgerichtet wird.
const ALIGN_MIN: float = 0.001

## Das Profil der Person, die den Hund führt.
var profile: CitizenProfile
## Körper mit Kopf, Ohren, Schwanz und Halsband.
var body: MeshInstance3D
## Beingelenk vorne (+z) mit einem Beinpaar.
var front_legs: Node3D
## Beingelenk hinten (−z) mit einem Beinpaar.
var back_legs: Node3D
## Die leuchtende Leine zwischen Hand und Halsband.
var leash: MeshInstance3D
## Hundeposition in der xz-Ebene.
var pos: Vector2 = Vector2.ZERO
## Laufphase in rad für die Beinanimation.
var phase: float = 0.0
## Ziel-Blickrichtung in rad.
var yaw_target: float = 0.0
## Letzte Handposition der Person, für [method leash_length].
var last_hand: Vector3 = Vector3.ZERO


## Baut Körper, Beingelenke und Leine und setzt den Hund hinter die Person.
func setup(p_profile: CitizenProfile, start: Vector2, owner_heading: Vector2) -> void:
	top_level = true
	profile = p_profile
	pos = DogMotion.goal(start, owner_heading)
	position = Vector3(pos.x, 0.0, pos.y)
	body = MeshInstance3D.new()
	body.mesh = CharacterMesh.build(DogParts.body(profile))
	body.position.y = DogParts.LEG_LENGTH
	VisibilityFade.apply(body, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	add_child(body)
	front_legs = _add_leg_pair(DogParts.LEG_JOINT_Z)
	back_legs = _add_leg_pair(-DogParts.LEG_JOINT_Z)
	scale = Vector3.ONE * profile.dog_size
	_add_leash()


## Beingelenk bei z mit herabhängendem Beinpaar; das Meshpivot ist unten.
func _add_leg_pair(z: float) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = Vector3(0.0, DogParts.LEG_LENGTH, z)
	add_child(joint)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = CharacterMesh.build(DogParts.legs(profile))
	mesh.position = Vector3(0.0, -DogParts.LEG_LENGTH, 0.0)
	VisibilityFade.apply(mesh, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	joint.add_child(mesh)
	return joint


## Die Neon-Leine als Box der Länge 1; sie wird auf die Länge skaliert.
func _add_leash() -> void:
	leash = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(LEASH_THICKNESS, LEASH_THICKNESS, 1.0)
	leash.mesh = box
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = NeonPalette.LEASH
	material.emission_enabled = true
	material.emission = NeonPalette.LEASH
	material.emission_energy_multiplier = LEASH_ENERGY
	leash.material_override = material
	leash.top_level = true
	VisibilityFade.apply(leash, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	add_child(leash)


## Fortschritt des Hundes: Ziel, Leine, Drehung und Beinanimation.
## Die sechs Parameter sind hier ausnahmsweise erlaubt.
func advance(
	delta: float,
	owner_pos: Vector2,
	owner_heading: Vector2,
	owner_speed: float,
	ground_y: float,
	hand: Vector3
) -> void:
	var goal_pos: Vector2 = DogMotion.goal(owner_pos, owner_heading)
	var before: Vector2 = pos
	pos = DogMotion.step(pos, goal_pos, owner_pos, owner_speed, delta)
	var moved: float = before.distance_to(pos)
	position = Vector3(pos.x, ground_y, pos.y)
	if moved > MOVING_MIN:
		yaw_target = atan2(pos.x - before.x, pos.y - before.y)
	rotation.y = lerp_angle(rotation.y, yaw_target, minf(1.0, TURN_SPEED * delta))
	_animate_legs(delta, moved)
	_update_leash(hand)


## Im Lauf: Phase fortschreiben; im Stehen: Beine in die Ruhehaltung zurück.
func _animate_legs(delta: float, moved: float) -> void:
	if moved > MOVING_MIN:
		phase += moved * DogMotion.STRIDE_PER_METER
		front_legs.rotation.x = DogMotion.leg_angle(phase, true)
		back_legs.rotation.x = DogMotion.leg_angle(phase, false)
	else:
		front_legs.rotation.x = move_toward(front_legs.rotation.x, 0.0, REST_SPEED * delta)
		back_legs.rotation.x = move_toward(back_legs.rotation.x, 0.0, REST_SPEED * delta)


## Leinenansatz in Weltkoordinaten; die Skalierung steckt in der eigenen Transform.
func collar_world() -> Vector3:
	return transform * (DogParts.COLLAR_POINT + Vector3(0.0, HEAD_OFFSET, 0.0))


## Leine: mitt zwischen Hand und Halsband, zur Halsbandseite ausgerichtet.
func _update_leash(hand: Vector3) -> void:
	last_hand = hand
	var to: Vector3 = collar_world()
	var from: Vector3 = hand
	var length: float = from.distance_to(to)
	var mid: Vector3 = (from + to) * 0.5
	var direction: Vector3 = to - from
	var basis := Basis.IDENTITY
	if length > ALIGN_MIN and absf(direction.normalized().dot(Vector3.UP)) < 1.0 - ALIGN_MIN:
		basis = Basis.looking_at(direction.normalized(), Vector3.UP)
	leash.transform = Transform3D(basis.scaled_local(Vector3(1.0, 1.0, length)), mid)


## Aktuelle Leinenlänge: Abstand der zuletzt bekannten Hand zum Halsband.
func leash_length() -> float:
	return last_hand.distance_to(collar_world())
