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
## Above 21 inches (as a share of 17) the rim fills the tyre almost to the edge and the wheel
## grows instead: at [constant HUGE] (24 inches) by this much more, the rim in it hardly.
const BIG := 21.0 / 17.0
const HUGE := 24.0 / 17.0
const HUGE_WHEEL := 0.058
const HUGE_RIM := 0.042
## Rim versions (`felge_art`): factory, matt, gloss, chrome, two colours.
const MATT := 1
const GLOSS := 2
const CHROME := 3
const TWO_TONE := 4
## The rim's bed, edge and cap; the rest are spokes and face.
const BED := "MAT_Rim_Bett"
## Roughness, metallic and highlights of the versions that are plain material.
const LOOKS: Dictionary = {
	MATT: Vector3(1.0, 0.0, 0.1), GLOSS: Vector3(0.12, 0.1, 0.8), TWO_TONE: Vector3(0.2, 0.1, 0.7)
}
## Spinner blades follow the wheel this quickly and lose speed this slowly (rad/s per s).
const SPIN_UP := 14.0
const SPIN_DOWN := 3.5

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
## Colourable materials -> {farbe, rau, metall, glanz: as built; mi, s: where; bett}: of the
## factory wheel and of the mounted rim.
var _factory: Dictionary = {}
var _bought: Dictionary = {}
## Spinner blades on the wheels, their angle and speed (rad, rad/s; the wheel's own turns off).
var _blades: Array[Node3D] = []
var _blade_angle := 0.0
var _blade_speed := 0.0


## Scale of the whole wheel for rim size [param size] (1 = 17 inches).
static func wheel_scale(size: float) -> float:
	return 1.0 + (minf(size, BIG) - 1.0) * GROW + _beyond(size) * HUGE_WHEEL


## Scale of the rim inside the tyre for rim size [param size].
static func rim_scale(size: float) -> float:
	return minf(size, BIG) + _beyond(size) * HUGE_RIM


## 0 up to 21 inches, 1 at 24.
static func _beyond(size: float) -> float:
	return clampf((size - BIG) / (HUGE - BIG), 0.0, 1.0)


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
		for part: Node3D in (_rims[wheel] as Node3D).get_children():
			if part.name != &"Reifen":
				part.scale = Vector3(1.0, rim_scale(size), rim_scale(size))
	_dress(_factory, plan)
	_dress(_bought, plan)


## The blades of a spinner rim: [param speed] is the wheel's, [param spin] its angle. They are
## dragged along, and go on turning once the car stands.
func turn(speed: float, spin: float, delta: float) -> void:
	if _blades.is_empty():
		return
	var rate := SPIN_UP if absf(speed) > absf(_blade_speed) else SPIN_DOWN
	_blade_speed = move_toward(_blade_speed, speed, rate * delta)
	_blade_angle = fmod(_blade_angle + _blade_speed * delta, TAU)
	for blade: Node3D in _blades:
		var right := absf((blade.get_parent() as Node3D).rotation.y) > 1.0
		blade.rotation.x = (_blade_angle - spin) * (-1.0 if right else 1.0)


func _remove() -> void:
	for wheel: MeshInstance3D in _rims:
		wheel.mesh = _meshes[wheel]
		wheel.remove_child(_rims[wheel])
		(_rims[wheel] as Node3D).queue_free()
	_rims.clear()
	_bought.clear()
	_blades.clear()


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
	for name: String in ["felge", "reifen", "spinner"]:
		if not parts.has(name):
			continue
		var mi := MeshInstance3D.new()
		mi.name = name.capitalize()
		mi.mesh = parts[name]
		holder.add_child(mi)
		for s: int in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name.begins_with(RIM):
				_own(mi, s, _bought)
		if name == "spinner":
			_blades.append(mi)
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
	list[copy] = {
		"farbe": base.albedo_color,
		"rau": base.roughness,
		"metall": base.metallic,
		"glanz": base.metallic_specular,
		"bett": base.resource_name.begins_with(BED),
		"mi": mi,
		"s": s,
	}


## Version and colours of [param plan] on the materials of [param list].
static func _dress(list: Dictionary, plan: Dictionary) -> void:
	var kind := clampi(int(plan.get("felge_art", 0)), 0, TWO_TONE)
	var wish := str(plan.get("felge_farbe", ""))
	var second := str(plan.get("felge_farbe2", ""))
	if second.is_empty():
		second = "#" + NeonPalette.ROOF_PROP.to_html(false)
	_tint(list, wish)
	for mat: StandardMaterial3D in list:
		var built: Dictionary = list[mat]
		var mi: MeshInstance3D = built["mi"]
		if mi.mesh == null:
			continue  # the factory wheel under a bought rim
		if kind == CHROME:
			var silver := NeonPalette.MOON if wish.is_empty() else Color(wish)
			mi.set_surface_override_material(built["s"], CarVinyl.chrome(silver))
			continue
		mi.set_surface_override_material(built["s"], mat)
		if kind == TWO_TONE and built["bett"]:
			mat.albedo_color = Color(second)
		var look: Vector3 = LOOKS.get(kind, Vector3(built["rau"], built["metall"], built["glanz"]))
		mat.roughness = look.x
		mat.metallic = look.y
		mat.metallic_specular = look.z


## The brightest rim surface takes [param wish], darker ones stay darker; "" = own colours.
static func _tint(list: Dictionary, wish: String) -> void:
	var top := 0.01
	for mat: StandardMaterial3D in list:
		top = maxf(top, (list[mat]["farbe"] as Color).v)
	for mat: StandardMaterial3D in list:
		var own: Color = list[mat]["farbe"]
		mat.albedo_color = own if wish.is_empty() else Color(wish).darkened(1.0 - own.v / top)
