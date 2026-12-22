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
const PLATE_HEIGHT := 1.75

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


## [param data] from [method InteriorLeaves.read]; call before entering the tree.
func build(data: Dictionary) -> void:
	position = data["pos"]
	_angle = data["winkel"]
	_middle = data["mitte"]
	_hinge.name = "Angel"
	add_child(_hinge)
	var mi := MeshInstance3D.new()
	mi.mesh = data["mesh"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	InteriorLook.apply(mi)
	_hinge.add_child(mi)


## Makes this the shut door of apartment [param label], opening along [param inward].
func lock(label: String, inward: Vector3, color: Color) -> void:
	_inward = inward
	_plate = Label3D.new()
	_plate.text = label
	_plate.font_size = 40
	_plate.pixel_size = 0.004
	_plate.modulate = color
	_plate.outline_modulate = NeonPalette.NIGHT_SKY
	var box := (_hinge.get_child(0) as MeshInstance3D).mesh.get_aabb()
	var thick := minf(box.size.x, box.size.z)
	_plate.position = _middle + Vector3(0, PLATE_HEIGHT, 0) - inward * (thick * 0.5 + 0.02)
	_plate.rotation.y = atan2(-inward.x, -inward.z)
	_hinge.add_child(_plate)
	var body := StaticBody3D.new()
	_shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = box.size
	_shape.shape = b
	_shape.position = box.get_center()
	body.add_child(_shape)
	add_child(body)


func set_plate(color: Color) -> void:
	if _plate != null:
		_plate.modulate = color


func _process(_delta: float) -> void:
	var f := RevolvingDoors.focus
	if _inward != Vector3.ZERO:
		# Whoever stands inside anyway must be able to walk out.
		_shape.disabled = is_open or (f.is_finite() and (to_local(f) - _middle).dot(_inward) > 0.0)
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
