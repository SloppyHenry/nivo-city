class_name MetroCar
extends Node3D
## Look of one subway car ([MetroStock]): fine near by, coarse further away, with doors, sashes
## and, towards the next car, the bellows. Only shows what it is told.

## Up to here small things are shown, up to there the whole car (m).
const SMALL_TO := 18.0
const NEAR_TO := 55.0
## Coupling: distance from the middle of the car (m).
const COUPLING := 7.5
const SASHES := 12

var kind := ""
var _near: Array[MeshInstance3D] = []
var _small: MeshInstance3D
var _far: MeshInstance3D
var _bellows: MeshInstance3D = null


## Car [param part] (`endwagen`, `mittelwagen`) with screens painted by [param signs].
static func create(p_kind: String, part: String, signs: Material, neon: Color) -> MetroCar:
	var out := MetroCar.new()
	out.kind = p_kind
	out._near.append(out._add(part, MetroStock.NEAR, signs))
	out._near.append(out._add(part, MetroStock.GRIPS, null))
	out._small = out._add(part, MetroStock.SMALL, signs)
	out._far = out._add(part, MetroStock.FAR, signs)
	out._far.visible = false
	for mi: MeshInstance3D in [out._near[0], out._near[1], out._small, out._far]:
		mi.set_instance_shader_parameter(&"neon", neon)
	return out


## Fine or coarse for an eye [param distance] m away.
func show_for(distance: float) -> void:
	var near := distance < NEAR_TO
	for mi: MeshInstance3D in _near:
		mi.visible = near
	_small.visible = distance < SMALL_TO
	_far.visible = not near
	if _bellows != null:
		_bellows.visible = near


## Paints the screens with [param signs]; null: as in the model.
func set_signs(signs: Material) -> void:
	for mi: MeshInstance3D in [_near[0], _small, _far]:
		_sign(mi, signs)


## Picture of the LED ceiling, [param fade] 0 to 1 on the way from [param before] to [param mood].
func set_mood(mood: int, before: int, fade: float) -> void:
	_near[0].set_instance_shader_parameter(&"mood", mood)
	_near[0].set_instance_shader_parameter(&"before", before)
	_near[0].set_instance_shader_parameter(&"fade", fade)


## Doors on both sides of the model, 0 closed to 1 open.
func set_doors(left: float, right: float) -> void:
	for mi: MeshInstance3D in [_near[0], _small]:
		mi.set_instance_shader_parameter(&"doors", Vector2(left, right))


## Sashes 0 closed to 1 tilted: six on the left of the model, then six on the right.
func set_sashes(open: PackedFloat32Array) -> void:
	for mi: MeshInstance3D in [_near[0], _small]:
		mi.set_instance_shader_parameter(&"sashes_left", _four(open, 0))
		mi.set_instance_shader_parameter(&"sashes_right", _four(open, 6))
		var rest := Vector4(open[4], open[5], open[10], open[11])
		mi.set_instance_shader_parameter(&"sashes_rest", rest)


## Bellows from end [param end] of the model (1 = +z, -1) to the neighbour's end at [param to]:
## its coupling with +z away from this car, seen from the model.
func set_bellows(end: float, to: Transform3D) -> void:
	var own := Transform3D(
		Basis(Vector3.UP, 0.0 if end > 0.0 else PI), Vector3(0, 0, end * COUPLING)
	)
	if _bellows == null:
		_bellows = _add(MetroStock.BELLOWS, "_balgen", null)
		_bellows.extra_cull_margin = 0.6
		_bellows.transform = own
	var at := own.affine_inverse() * to
	var b := at.basis
	_bellows.set_instance_shader_parameter(&"next_x", Vector4(b.x.x, b.y.x, b.z.x, at.origin.x))
	_bellows.set_instance_shader_parameter(&"next_y", Vector4(b.x.y, b.y.y, b.z.y, at.origin.y))
	_bellows.set_instance_shader_parameter(&"next_z", Vector4(b.x.z, b.y.z, b.z.z, at.origin.z))


static func _four(v: PackedFloat32Array, from: int) -> Vector4:
	return Vector4(v[from], v[from + 1], v[from + 2], v[from + 3])


func _add(car: String, part: String, signs: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MetroStock.mesh(kind, car, part)
	if signs != null:
		_sign(mi, signs)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sign(mi: MeshInstance3D, signs: Material) -> void:
	for i: int in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_material(i) == MetroStock.material(kind, "anzeige"):
			mi.set_surface_override_material(i, signs)
