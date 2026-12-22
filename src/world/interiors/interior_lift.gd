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
## Door plane of the authored buildings: the middle of the shaft wall, so open wings vanish in
## it; and that wall's hallway face, where display and call button sit.
const SHAFT_DOOR := 0.875
const SHAFT_FACE := 1.0
## The authored cabins start at the bottom of the floor slab, 0.25 m below the hallway floor.
const SLAB := 0.25
## Display and call button from the middle of the door on the hallway floor (m).
const DISPLAY_AT := Vector2(0, 2.42)
const CALL_AT := Vector2(0.67, 1.125)
## On the column on the right side of the cabin.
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


## Builds cabin and doors from [param parts] of the building (`kabine`, `tuer_l`, `tuer_r`,
## `anzeige`, `ruf`, see [member InteriorModel.lift_parts]); empty: the single models.
## [home]: keypad with key W (your own apartment); [art]: building kind, picks the keypad style.
func build(parts: Dictionary, dir: Vector3, floor_count := 1, home := false, art := "") -> void:
	facing = dir
	basis = Basis.looking_at(dir, Vector3.UP)
	if parts.is_empty():
		_add_single_models()
	else:
		_add_mesh(parts["kabine"], Vector3(0, -SLAB, 0))
		for side: String in ["l", "r"]:
			_add_leaf(_add_mesh(parts["tuer_" + side], Vector3(0, 0, -SHAFT_DOOR)))
		if parts.has("anzeige"):
			_signal = _add_mesh(parts["anzeige"], Vector3(DISPLAY_AT.x, DISPLAY_AT.y, -SHAFT_FACE))
		if parts.has("ruf"):
			_add_mesh(parts["ruf"], Vector3(CALL_AT.x, CALL_AT.y, -SHAFT_FACE))
	if _signal != null:
		_signal.material_override = _signal_material(false)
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
	if _signal != null:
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


## Cabin, door frame and wings for elevators the game generates (`innen/tueren`).
func _add_single_models() -> void:
	var cab := DoorModels.make(DoorModels.CABIN)
	cab.position.y = -SLAB
	add_child(cab)
	var door := DoorModels.make(DoorModels.LIFT)
	door.position.z = -FRONT - 0.1
	add_child(door)
	for side: String in ["_l", "_r"]:
		_add_leaf(DoorModels.part(door, side))
	_signal = DoorModels.part(door, "_anzeige")


func _add_mesh(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	InteriorLook.apply(mi)
	add_child(mi)
	return mi


func _add_leaf(leaf: Node3D) -> void:
	_leaves.append(leaf)


static func _signal_material(riding: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var c := NeonPalette.NEON_ORANGE if riding else NeonPalette.NEON_GREEN
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 1.5
	return mat
