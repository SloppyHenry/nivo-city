class_name InteriorLift
extends Node3D
## Visible elevator of a floor: cabin from the GLB and two
## sliding doors. Riding means: doors close, the floor is swapped behind the closed
## doors, doors open. Lives in the [InteriorRoom] (model local), stands
## on the floor of the current floor level, the door faces [member facing].

signal doors_moved(open: bool)

const DOOR_TIME := 0.45
## Half door width (one wing) and distance of the door in front of the cabin center (m).
const LEAF := 0.5
const LEAF_HEIGHT := 2.25
const FRONT := 0.72
## Display above the door: lit while the cabin is moving.
const SIGNAL_SIZE := Vector3(0.5, 0.08, 0.04)
## In front of the cabin's neon cube (x 0.5–0.75), which would otherwise cover the keypad.
const PANEL_POS := Vector3(0.48, 1.35, -0.375)

var facing := Vector3.FORWARD
## Keypad on the right inner wall.
var panel: InteriorLiftPanel = null
var is_open := true
var _leaves: Array[Node3D] = []
var _signal: MeshInstance3D = null
var _tween: Tween = null


## Builds cabin and doors. [cab]/[door] may be missing (then stand-in bodies).
## [home]: keypad with key W (your own apartment).
func build(cab: Mesh, door: Mesh, dir: Vector3, floor_count := 1, home := false) -> void:
	facing = dir
	basis = Basis.looking_at(dir, Vector3.UP)
	if cab != null:
		var mi := MeshInstance3D.new()
		mi.mesh = cab
		InteriorLook.apply(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(side * LEAF * 0.5, 0, -FRONT)
		var mi := MeshInstance3D.new()
		mi.mesh = door if door != null else _plain_leaf()
		mi.position.y = 0.0 if door != null else LEAF_HEIGHT * 0.5
		leaf.add_child(mi)
		add_child(leaf)
		_leaves.append(leaf)
	_signal = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = SIGNAL_SIZE
	_signal.mesh = box
	_signal.position = Vector3(0, 2.4, -FRONT - 0.05)
	_signal.material_override = _signal_material(false)
	add_child(_signal)
	_place_leaves(1.0)
	panel = InteriorLiftPanel.new()
	panel.name = "Tastenfeld"
	panel.position = PANEL_POS
	panel.rotation.y = -PI / 2  # front faces into the cabin (-X)
	add_child(panel)
	panel.build(floor_count, home)


## Doors open ([open] = true) or closed; [signal doors_moved] after the movement.
func move_doors(open: bool) -> void:
	if _tween != null:
		_tween.kill()
	is_open = open
	_signal.material_override = _signal_material(not open)
	_tween = create_tween()
	_tween.tween_method(_place_leaves, 0.0 if open else 1.0, 1.0 if open else 0.0, DOOR_TIME)
	_tween.tween_callback(func() -> void: doors_moved.emit(open))


## Is [local_pos] (room local) inside the cabin?
func contains(local_pos: Vector3) -> bool:
	var p := basis.inverse() * (local_pos - position)
	return absf(p.x) <= 0.75 and absf(p.z) <= 0.75


## 0 = closed (wings in the middle), 1 = open (wings to the side).
func _place_leaves(t: float) -> void:
	for i: int in _leaves.size():
		var side := -1.0 if i == 0 else 1.0
		_leaves[i].position.x = side * (LEAF * 0.5 + t * LEAF * 0.9)


static func _plain_leaf() -> Mesh:
	var box := BoxMesh.new()
	box.size = Vector3(LEAF, LEAF_HEIGHT, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL
	mat.metallic = 0.6
	box.material = mat
	return box


static func _signal_material(riding: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var c := NeonPalette.NEON_ORANGE if riding else NeonPalette.NEON_GREEN
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 1.5
	return mat
