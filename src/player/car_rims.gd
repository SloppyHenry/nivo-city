class_name CarRims
extends RefCounted
## Rims of a build plan on a loaded [PlayerCarModel]: a rim with its own tyre replaces the wheel
## mesh and rolls and steers with the wheel node. Bigger rims fill more of the tyre, the wheel
## itself hardly grows. Fit data from [CarParts].

const DIR := CarParts.DIR + "teile/"
## Materials of a rim that take the rim colour.
const RIM := "MAT_Rim"
## Share of the rim size that also makes the wheel bigger.
const GROW := 0.2

## Weak, see [CarLook].
var _model: PlayerCarModel:
	get:
		return _model_ref.get_ref() as PlayerCarModel
	set(value):
		_model_ref = weakref(value)
var _model_ref: WeakRef = weakref(null)
var _fit: Dictionary = {}
var _shown := ""
## Wheel -> its own mesh and -> the mounted rim.
var _meshes: Dictionary = {}
var _rims: Dictionary = {}
## Colourable materials -> their own colour: of the factory wheel and of the mounted rim.
var _factory: Dictionary = {}
var _bought: Dictionary = {}


## Scale of the whole wheel for rim size [param size] (1 = 17 inches).
static func wheel_scale(size: float) -> float:
	return 1.0 + (size - 1.0) * GROW


func setup(model: PlayerCarModel) -> void:
	_model = model
	_fit = CarParts.fit_of(model.model.typ)
	var name := str(_fit.get("felgenmaterial", ""))
	for wheel: Node3D in model.wheels:
		var mi := wheel as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		_meshes[mi] = mi.mesh
		for s: int in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name == name:
				_own(mi, s, _factory)


## Shows rim, rim colour and size ([param size]: 1 = 17 inches) of [param plan].
func apply(plan: Dictionary, size: float) -> void:
	var id := str(plan.get("felge", ""))
	if not (_fit.get("teile", {}) as Dictionary).has(id):
		id = ""
	if id != _shown:
		_shown = id
		_remove()
		if not id.is_empty():
			for wheel: MeshInstance3D in _meshes:
				_mount(wheel, id)
	for wheel: MeshInstance3D in _rims:
		var rim := (_rims[wheel] as Node3D).get_child(0) as Node3D
		rim.scale = Vector3(1.0, size, size)
	var wish := str(plan.get("felge_farbe", ""))
	_tint(_factory, wish)
	_tint(_bought, wish)


func _remove() -> void:
	for wheel: MeshInstance3D in _rims:
		wheel.mesh = _meshes[wheel]
		wheel.remove_child(_rims[wheel])
		(_rims[wheel] as Node3D).queue_free()
	_rims.clear()
	_bought.clear()


## Rim [param id] and its tyre in place of the mesh of [param wheel].
func _mount(wheel: MeshInstance3D, id: String) -> void:
	var fit: Dictionary = _fit["teile"][id]
	var parts := CarParts.meshes_of(DIR + id + ".glb")
	if not parts.has("felge") or not parts.has("reifen"):
		return
	var right := String(wheel.name).ends_with("r")
	var holder := Node3D.new()
	holder.name = "Felge"
	holder.position = CarParts.vec(fit.get("position_rechts" if right else "position"))
	holder.rotation.y = PI if right else 0.0
	holder.scale = CarParts.vec(fit.get("skalierung"))
	for name: String in ["felge", "reifen"]:
		var mi := MeshInstance3D.new()
		mi.name = name.capitalize()
		mi.mesh = parts[name]
		holder.add_child(mi)
		for s: int in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name.begins_with(RIM):
				_own(mi, s, _bought)
	wheel.mesh = null
	wheel.add_child(holder)
	_rims[wheel] = holder


## A private copy of surface [param s], kept in [param list] with its own colour.
static func _own(mi: MeshInstance3D, s: int, list: Dictionary) -> void:
	var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
	if base == null:
		return
	var copy := base.duplicate() as StandardMaterial3D
	mi.set_surface_override_material(s, copy)
	list[copy] = base.albedo_color


## The brightest rim surface takes [param wish], darker ones stay darker; "" = own colours.
static func _tint(list: Dictionary, wish: String) -> void:
	var top := 0.01
	for mat: StandardMaterial3D in list:
		top = maxf(top, (list[mat] as Color).v)
	for mat: StandardMaterial3D in list:
		var own: Color = list[mat]
		mat.albedo_color = own if wish.is_empty() else Color(wish).darkened(1.0 - own.v / top)
