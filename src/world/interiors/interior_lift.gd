class_name InteriorLift
extends Node3D
## Visible elevator of a floor: cabin from the GLB and two sliding doors. The doors stay
## closed until the figure walks up to them or stands in the cabin. Riding means: doors close,
## the floor is swapped behind the closed doors, doors open. Lives in the [InteriorRoom]
## (model local), stands on the floor of the current floor level, the door faces [member facing].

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
## The doors open for a figure this far in front of them (m) or in the cabin.
const CALL_RANGE := 1.8

var facing := Vector3.FORWARD
## Keypad on the right inner wall.
var panel: InteriorLiftPanel = null
var is_open := false
## Set while riding: the doors stay as they were moved, whoever stands in front.
var hold := false
var _leaves: Array[Node3D] = []
var _signal: MeshInstance3D = null
var _tween: Tween = null
## Cabin walls as collision (the GLB cabin is visual only); the door shape blocks when closed.
var _door_shape: CollisionShape3D = null


## Builds cabin and doors. [cab]/[door] may be missing (then stand-in bodies).
## [home]: keypad with key W (your own apartment); [art]: building kind, picks the keypad style.
func build(cab: Mesh, door: Mesh, dir: Vector3, floor_count := 1, home := false, art := "") -> void:
	facing = dir
	basis = Basis.looking_at(dir, Vector3.UP)
	if cab != null:
		var mi := MeshInstance3D.new()
		mi.mesh = cab
		InteriorLook.apply(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	else:
		_add_plain_cab()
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
	_place_leaves(1.0 if is_open else 0.0)
	_add_walls()
	panel = InteriorLiftPanel.new()
	panel.name = "Tastenfeld"
	panel.position = PANEL_POS
	panel.rotation.y = -PI / 2  # front faces into the cabin (-X)
	add_child(panel)
	panel.build(floor_count, home, art)


func _process(_delta: float) -> void:
	if hold or (_tween != null and _tween.is_running()):
		return
	var near := _figure_near()
	if near != is_open:
		move_doors(near)


## Is the walking figure ([member RevolvingDoors.focus]) in the cabin or just in front of it?
func _figure_near() -> bool:
	var f := RevolvingDoors.focus
	if not f.is_finite() or not is_inside_tree():
		return false
	var p := to_local(f)
	var level := p.y > -1.0 and p.y < 2.5
	return level and absf(p.x) <= LEAF * 2.0 and p.z <= FRONT and p.z >= -FRONT - CALL_RANGE


## Doors for a ride: closed ones stay closed ([member hold]) until opened again this way.
func ride_doors(open: bool) -> void:
	hold = not open
	move_doors(open)


## Doors open ([open] = true) or closed; [signal doors_moved] after the movement.
func move_doors(open: bool) -> void:
	if _tween != null:
		_tween.kill()
	is_open = open
	if not open and _door_shape != null:
		_door_shape.disabled = false
	_signal.material_override = _signal_material(not open)
	_tween = create_tween()
	_tween.tween_method(_place_leaves, 0.0 if open else 1.0, 1.0 if open else 0.0, DOOR_TIME)
	_tween.tween_callback(
		func() -> void:
			if open and _door_shape != null:
				_door_shape.disabled = true
			doors_moved.emit(open)
	)


## Is [local_pos] (room local) inside the cabin?
func contains(local_pos: Vector3) -> bool:
	var p := basis.inverse() * (local_pos - position)
	return absf(p.x) <= 0.75 and absf(p.z) <= 0.75


## 0 = closed (wings in the middle), 1 = open (wings to the side).
func _place_leaves(t: float) -> void:
	for i: int in _leaves.size():
		var side := -1.0 if i == 0 else 1.0
		_leaves[i].position.x = side * (LEAF * 0.5 + t * LEAF * 0.9)


## Collision: back, sides, the jambs beside the door and the door itself (off while open).
func _add_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Kabinenwand"
	add_child(body)
	var h := LEAF_HEIGHT + 0.3
	var w := FRONT * 2.0 + 0.1
	var jamb := (w - LEAF * 2.0) * 0.5
	var parts: Array[Array] = [
		[Vector3(w, h, 0.1), Vector3(0, h * 0.5, FRONT + 0.05)],
		[Vector3(0.1, h, w), Vector3(-FRONT - 0.05, h * 0.5, 0)],
		[Vector3(0.1, h, w), Vector3(FRONT + 0.05, h * 0.5, 0)],
		[Vector3(jamb, h, 0.1), Vector3(-(LEAF + jamb * 0.5), h * 0.5, -FRONT)],
		[Vector3(jamb, h, 0.1), Vector3(LEAF + jamb * 0.5, h * 0.5, -FRONT)],
		[Vector3(LEAF * 2.0, h, 0.1), Vector3(0, h * 0.5, -FRONT)],
	]
	for part: Array in parts:
		var box := BoxShape3D.new()
		box.size = part[0]
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.position = part[1]
		body.add_child(cs)
		_door_shape = cs
	_door_shape.disabled = is_open


## Stand-in cabin without a GLB cabin: back, side walls, ceiling and a door frame.
func _add_plain_cab() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL
	mat.metallic = 0.5
	mat.roughness = 0.4
	var h := LEAF_HEIGHT + 0.3
	var w := FRONT * 2.0
	var parts: Array[Array] = [
		[Vector3(w, h, 0.06), Vector3(0, h * 0.5, FRONT)],
		[Vector3(0.06, h, w), Vector3(-FRONT, h * 0.5, 0)],
		[Vector3(0.06, h, w), Vector3(FRONT, h * 0.5, 0)],
		[Vector3(w, 0.06, w), Vector3(0, h, 0)],
		[Vector3(w, 0.3, 0.08), Vector3(0, h - 0.15, -FRONT)],
		[
			Vector3((w - LEAF * 2.0) * 0.5, h, 0.08),
			Vector3(-(LEAF + (w - LEAF * 2.0) * 0.25), h * 0.5, -FRONT)
		],
		[
			Vector3((w - LEAF * 2.0) * 0.5, h, 0.08),
			Vector3(LEAF + (w - LEAF * 2.0) * 0.25, h * 0.5, -FRONT)
		],
	]
	for part: Array in parts:
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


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
