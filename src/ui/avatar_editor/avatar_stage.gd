class_name AvatarStage
extends Node3D
## 3D-Bühne des Editors: Glow, Neon-Podest, Licht, Avatar und Kamera.

## Region je Kategorie: Bone, Kameraabstand, Höhenversatz.
## Chibi-Proportionen (G2.10): Kopf = Head-Knochen bis +0,45 m, Beine bis 0,68 m.
const REGIONS: Dictionary = {
	"koerper": ["Chest", 5.4, -0.25],
	"kopf": ["Head", 2.8, 0.22],
	"gesicht": ["Head", 2.2, 0.22],
	"haare": ["Head", 3.2, 0.3],
	"oberteil": ["Chest", 2.8, -0.25],
	"jacke": ["Chest", 3.4, -0.25],
	"hose": ["LeftUpperLeg", 3.0, -0.28],
	"schuhe": ["LeftFoot", 2.4, 0.1],
	"accessoires": ["Chest", 4.2, -0.1],
}
const SPIN_DAMP := 4.0

var avatar: Avatar
var cam: AvatarCamera
var _spin: float = 0.0


func _ready() -> void:
	_build_environment()
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.7
	disc.bottom_radius = 0.75
	disc.height = 0.04
	floor_mesh.mesh = disc
	floor_mesh.position.y = -0.02
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.ASPHALT
	mat.emission_enabled = true
	mat.emission = NeonPalette.NEON_CYAN
	mat.emission_energy_multiplier = 0.04
	floor_mesh.material_override = mat
	add_child(floor_mesh)
	avatar = Avatar.new()
	add_child(avatar)
	cam = AvatarCamera.new()
	add_child(cam)


## Kamera auf die Region der Kategorie [param slot].
func focus_slot(slot: String, instant: bool = false) -> void:
	var r: Array = REGIONS.get(slot, REGIONS["koerper"])
	var p: Vector3 = avatar.bone_position(str(r[0]))
	var target := Vector3(0.0, maxf(p.y + float(r[2]), 0.15), 0.0)
	if slot == "koerper" or slot == "accessoires":
		target.y = 0.92 * avatar.config.height if slot == "koerper" else p.y + float(r[2])
	cam.focus(target, float(r[1]), instant)


## Mausrad: [param steps] > 0 zoomt heraus.
func zoom(steps: float) -> void:
	cam.zoom_by(steps)


## Mausziehen: Drehimpuls in Radiant pro Sekunde.
func drag(relative_x: float) -> void:
	avatar.rotation.y += relative_x * 0.012
	_spin = relative_x * 0.6


func _process(delta: float) -> void:
	if absf(_spin) > 0.001:
		avatar.rotation.y += _spin * delta
		_spin = move_toward(_spin, 0.0, absf(_spin) * SPIN_DAMP * delta + 0.01)


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.AMBIENT_SKY
	env.ambient_light_energy = 0.9
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_light(NeonPalette.MOON, Vector3(-40, 35, 0), 1.0)
	_light(NeonPalette.NEON_PINK, Vector3(-15, -120, 0), 0.8)
	_light(NeonPalette.NEON_CYAN, Vector3(-15, 120, 0), 0.8)


func _light(color: Color, rot_deg: Vector3, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.rotation_degrees = rot_deg
	add_child(l)
