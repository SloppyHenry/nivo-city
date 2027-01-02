class_name InteriorLeaf
extends Node3D
## One door leaf of an authored building interior, hung on its hinge as in the model.
## Room and stairwell doors swing open when anybody on foot comes near and never block.
## Apartment doors ([method lock]) stay shut with a number plate: their way in is the
## interaction ([InteriorFlats]).

const TIME := 0.35
## Opens for a figure this close to the middle of the opening (m), shuts a bit further out.
const NEAR := 1.7
const FAR := 2.1

var is_open := false
var _hinge := Node3D.new()
## Middle of the closed leaf at the floor, seen from the hinge.
var _middle := Vector3.ZERO
var _angle := PI * 0.5
var _tween: Tween = null
## Into the apartment (room local); zero for doors that open by themselves.
var _inward := Vector3.ZERO
var _shape: CollisionShape3D = null
var _plate: Label3D = null
## Middle of the plate field on the hallway side, from the hinge.
var _field := Vector3.INF


## [param data] from [method InteriorLeaves.read]; call before entering the tree.
func build(data: Dictionary) -> void:
	position = data["pos"]
	_angle = data["winkel"]
	_middle = data["mitte"]
	_hinge.name = "Angel"
	add_child(_hinge)
	var mi := MeshInstance3D.new()
	mi.mesh = data["mesh"]
	mi.scale = data.get("streckung", Vector3.ONE)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	InteriorLook.apply(mi)
	_hinge.add_child(mi)
	if data.get("zu", false):
		_block()
		set_process(false)
	_field = data.get("schild", Vector3.INF)
	if data.get("treppe", false) and _field.is_finite():  # the floor number, on both sides
		for side: float in [1.0, -1.0]:
			_add_plate(_floor_name(int(data["etage"])), NeonPalette.UI_TEXT, side)


## Makes this the shut door of apartment [param label], opening along [param inward].
func lock(label: String, inward: Vector3, color: Color) -> void:
	_inward = inward
	_plate = _add_plate(label, color, 1.0)
	_block()


## Middle of the closed leaf at the floor (world).
func middle() -> Vector3:
	return to_global(_middle)


## Whether the closed leaf runs along x.
func is_along_x() -> bool:
	return absf(_middle.x) > absf(_middle.z)


## Holds the door shut for whoever is not behind it in direction [param inward] (room local);
## zero lets go again.
func hold(inward: Vector3) -> void:
	_inward = inward
	if inward != Vector3.ZERO and _shape == null:
		_block()
	if inward == Vector3.ZERO and _shape != null:
		_shape.disabled = true


## Makes the shut leaf solid.
func _block() -> void:
	var box := (_hinge.get_child(0) as MeshInstance3D).mesh.get_aabb()
	var body := StaticBody3D.new()
	_shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = box.size
	_shape.shape = b
	_shape.position = box.get_center()
	body.add_child(_shape)
	add_child(body)


## Text on the plate field of the leaf: hallway side ([param side] 1) or the back (-1).
func _add_plate(text: String, color: Color, side: float) -> Label3D:
	var along_x := is_along_x()
	var face := Vector3(0, 0, _field.z) if along_x else Vector3(_field.x, 0, 0)
	var out := face.normalized() * side
	var label := DoorModels.plate(text, color, out)
	label.position = _field - face + face * side + out * FlatDoors.PLATE_OUT
	_hinge.add_child(label)
	return label


static func _floor_name(index: int) -> String:
	return "EG" if index == 0 else str(index)


func set_plate(color: Color) -> void:
	if _plate != null:
		_plate.modulate = color


func _process(_delta: float) -> void:
	var f := RevolvingDoors.focus
	if _inward != Vector3.ZERO:
		# Whoever stands inside anyway must be able to walk out.
		var behind := f.is_finite() and (to_local(f) - _middle).dot(_inward) > 0.0
		_shape.disabled = is_open or behind
		if _plate == null and is_open != (behind and _reaches(f)):
			swing(not is_open)
		return
	var near := _reaches(f)
	for other: Vector3 in RevolvingDoors.others:
		near = near or _reaches(other)
	if near != is_open:
		swing(near)


## Is the figure at [param at] (world) close enough to hold the door open?
func _reaches(at: Vector3) -> bool:
	if not at.is_finite():
		return false
	var p := to_local(at) - _middle
	return p.y > -1.0 and p.y < 2.0 and Vector2(p.x, p.z).length() < (FAR if is_open else NEAR)


## Swings the leaf open or shut.
func swing(open: bool) -> Tween:
	is_open = open
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_hinge, "rotation:y", _angle if open else 0.0, TIME)
	return _tween
