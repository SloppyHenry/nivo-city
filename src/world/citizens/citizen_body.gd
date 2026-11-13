class_name CitizenBody
extends Node3D
## Der sichtbare Voxel-Körper einer Person mit Laufanimation.
##
## Blickrichtung ist +z. Beine und Arme sind Gelenk-Knoten; ihre Meshes haben
## das Pivot unten und hängen daher unter dem Gelenk nach unten.

## Phasenfortschritt in Radiant je zurückgelegtem Meter.
const STRIDE_PER_METER: float = 2.6
## Max. Beinwinkel in rad.
const LEG_SWING: float = 0.7
## Arme schwingen gegenläufig, mit diesem Anteil der Beinbewegung.
const ARM_SWING_FACTOR: float = 0.8
## Höhe des Oberkörpers während der Laufbewegung.
const BOB_HEIGHT: float = 0.03
## Rückkehr in die Ruhehaltung pro Sekunde.
const EASE_SPEED: float = 10.0
## Vollkreis für die Phasenschleife.
const TAU_FULL: float = TAU
## Kopfhöhe über dem Torso für die Gesamthöhe.
const HEAD_HEIGHT: float = 0.4

## Das Profil, aus dem der Körper gebaut wurde.
var profile: CitizenProfile
## Laufphase in rad, 0..TAU.
var phase: float = 0.0
## linkes Hüftgelenk (x = −LEG_OFFSET_X)
var leg_left: Node3D
## rechtes Hüftgelenk (x = +LEG_OFFSET_X)
var leg_right: Node3D
## linkes Schultergelenk
var arm_left: Node3D
## rechtes Schultergelenk
var arm_right: Node3D
## Oberkörper mit Kopf, sitzt über den Hüften.
var upper: MeshInstance3D
## aktuelle Schrittstärke 0..1
var _amount: float = 0.0


## Baut den Körper aus dem Profil: Oberkörper und je zwei Bein- und Arm-Gelenke.
func setup(p_profile: CitizenProfile) -> void:
	profile = p_profile
	upper = MeshInstance3D.new()
	upper.mesh = CharacterMesh.build(CitizenParts.upper(profile))
	upper.position.y = CitizenParts.LEG_HEIGHT
	VisibilityFade.apply(upper, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	add_child(upper)
	var pos: Vector3 = Vector3(-CitizenParts.LEG_OFFSET_X, CitizenParts.LEG_HEIGHT, 0.0)
	leg_left = _joint(pos, CitizenParts.leg(profile), CitizenParts.LEG_HEIGHT)
	pos = Vector3(CitizenParts.LEG_OFFSET_X, CitizenParts.LEG_HEIGHT, 0.0)
	leg_right = _joint(pos, CitizenParts.leg(profile), CitizenParts.LEG_HEIGHT)
	var arm_y: float = CitizenParts.LEG_HEIGHT + CitizenParts.TORSO_HEIGHT
	var arm_pos: Vector3 = Vector3(-CitizenParts.ARM_OFFSET_X, arm_y, 0.0)
	arm_left = _joint(arm_pos, CitizenParts.arm(profile), CitizenParts.ARM_HEIGHT)
	arm_pos = Vector3(CitizenParts.ARM_OFFSET_X, arm_y, 0.0)
	arm_right = _joint(arm_pos, CitizenParts.arm(profile), CitizenParts.ARM_HEIGHT)
	scale = Vector3(
		profile.height_scale * profile.build, profile.height_scale, profile.height_scale
	)


## Gelenk-Knoten mit herabhängendem Mesh; drop ist die Höhe des Meshes.
func _joint(pos: Vector3, model: VoxelModel, drop: float) -> Node3D:
	var joint: Node3D = Node3D.new()
	joint.position = pos
	add_child(joint)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = CharacterMesh.build(model)
	mesh.position.y = -drop
	VisibilityFade.apply(mesh, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	joint.add_child(mesh)
	return joint


## Winkel der Bein- bzw. Armachse bei der Phase p.
static func swing_angle(p: float) -> float:
	return sin(p)


## Fortschrittsanimation: moved ist die in diesem Frame zurücklegte Strecke in
## Metern; walking steuert die Schrittstärke.
func animate(delta: float, moved: float, walking: bool) -> void:
	if walking:
		phase = fmod(phase + moved * STRIDE_PER_METER, TAU_FULL)
		_amount = move_toward(_amount, 1.0, EASE_SPEED * delta)
	else:
		_amount = move_toward(_amount, 0.0, EASE_SPEED * delta)
	var s: float = swing_angle(phase) * LEG_SWING * _amount
	leg_left.rotation.x = s
	leg_right.rotation.x = -s
	arm_left.rotation.x = -s * ARM_SWING_FACTOR
	arm_right.rotation.x = s * ARM_SWING_FACTOR
	var bob: float = absf(sin(phase)) * BOB_HEIGHT * _amount
	upper.position.y = CitizenParts.LEG_HEIGHT + bob


## Gesamthöhe der Person in Metern, von Sohle bis Haarscheitel.
func total_height() -> float:
	return (
		(CitizenParts.LEG_HEIGHT + CitizenParts.TORSO_HEIGHT + HEAD_HEIGHT) * profile.height_scale
	)
