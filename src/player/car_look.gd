class_name CarLook
extends RefCounted
## Shows a build plan ([TuningRules]) on a loaded [PlayerCarModel]: paint and finish, headlight
## colour, window tint, ride height, licence plates and underglow. Body parts come from
## [CarParts], rims from [CarRims], vinyls from [CarVinyl]. Display only, the same for the own
## car, other players' cars and the workshop preview.

## Finish index -> roughness and metallic of the paint.
const FINISH_ROUGH: Array[float] = [1.0, 0.35, 0.3, 0.3, 0.08, 0.12]
const FINISH_METAL: Array[float] = [0.0, 0.1, 0.6, 0.3, 0.0, 0.9]
## Highlights of the paint: matt has next to none.
const FINISH_SPECULAR: Array[float] = [0.1, 0.5, 0.5, 0.5, 0.8, 0.5]
## Window tint index -> brightness factor of the glass.
const TINT: Array[float] = [1.0, 0.55, 0.22]
## Licence plate size in metres and its text size.
const PLATE_SIZE := Vector2(0.52, 0.12)
const PLATE_FONT := 46
## Text on the plates while the player has not chosen one.
const DEFAULT_PLATE := "NIVO"
## Plate nodes of the game model per end.
const PLATE_NODES: Dictionary = {"vorn": "Plate_Front", "hinten": "Plate_Rear"}
## The tow hook of a car; the rear plate stands this far (m) above it, so it hides no letter.
const HOOK := "*_kupplung"
const HOOK_GAP := 0.075
## Glow energy of a recoloured headlight.
const HEADLIGHT_ENERGY := 2.0
## Glowing red of the tail lights and amber of the indicator glass in every vehicle model.
const TAIL_MATERIAL := "vx_neon_ff241b"
const AMBER_MATERIAL := "vx_neon_ff9410"
## Second paint colours this close in hue to the paint are a shade of it (sills); others such as
## a black roof keep their own colour.
const SHADE_HUE := 0.06
const SHADE_SATURATION := 0.15

## The model holds its [CarLook]: a strong reference back would keep both alive for ever.
var _model: PlayerCarModel:
	get:
		return _model_ref.get_ref() as PlayerCarModel
	set(value):
		_model_ref = weakref(value)
var _model_ref: WeakRef = weakref(null)
var _paint: Array[StandardMaterial3D] = []
## Shades of the paint: material -> brightness relative to it.
var _shades: Dictionary = {}
var _second: Array[StandardMaterial3D] = []
## Paint of the car as built (the model's own and the one shown without a plan).
var _model_paint := Color.WHITE
var _base := Color.WHITE
var _heads: Array[StandardMaterial3D] = []
var _tails: Array[StandardMaterial3D] = []
var _glass: Array[StandardMaterial3D] = []
var _glass_base: Array[Color] = []
var _wheel_y: Array[float] = []
var _plates: Array[Label3D] = []
var _glow := CarUnderglow.new()
var _parts := CarParts.new()
var _rims := CarRims.new()
var _vinyl := CarVinyl.new()


## Takes the materials of [param model] apart once; [param car] holds plates and glow.
func setup(model: PlayerCarModel, car: Node3D) -> void:
	_model = model
	var roles := VehicleModels.light_roles(model.scene)
	var seen: Dictionary = {}
	for mi: MeshInstance3D in model.scene.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			var mat := _own(mi, s, seen)
			if mat == null:
				continue
			var role := str(roles.get(mi.mesh.surface_get_material(s).resource_name, ""))
			_sort(mat, mi, s, role)
	_find_shades()
	for w: Node3D in model.wheels:
		_wheel_y.append(w.position.y)
	for end: String in ["vorn", "hinten"]:
		_plates.append(_plate(model.scene, end))
	_glow.setup(Vector2(model.model.breite_m, model.model.laenge_m))
	car.add_child(_glow)
	_vinyl.setup(model.model.typ)
	_parts.setup(model)
	_parts.mounted = CarVinyl.place.bind(model.scene)
	if not _paint.is_empty():
		_parts.paint = _paint[0]
	_rims.setup(model)


## The stereo in the boot on the beat, see [method CarParts.pulse].
func pulse(out: float) -> void:
	_parts.pulse(out, Settings.data.display.reduce_flashing)


## Turns the blades of a spinner rim, see [method CarRims.turn].
func turn_rims(speed: float, spin: float, delta: float) -> void:
	_rims.turn(speed, spin, delta)


## Shows [param plan] ([param values] from [method TuningRules.values]).
func apply(plan: Dictionary, values: Dictionary) -> void:
	var paint := str(plan.get("lack", ""))
	var finish := clampi(int(plan.get("finish", 1)), 0, FINISH_ROUGH.size() - 1)
	var body := Color(paint) if not paint.is_empty() else _base
	for mat: StandardMaterial3D in _paint + _shades.keys():
		mat.albedo_color = body
		if _shades.has(mat):
			mat.albedo_color.v = body.v * float(_shades[mat])
		mat.roughness = FINISH_ROUGH[finish]
		mat.metallic = FINISH_METAL[finish]
		mat.metallic_specular = FINISH_SPECULAR[finish]
	var head := str(plan.get("licht", ""))
	for mat: StandardMaterial3D in _heads:
		mat.emission = Color(head) if not head.is_empty() else mat.albedo_color
		mat.emission_energy_multiplier = HEADLIGHT_ENERGY
	var tint: float = TINT[clampi(int(plan.get("toenung", 0)), 0, TINT.size() - 1)]
	for i: int in _glass.size():
		_glass[i].albedo_color = _glass_base[i] * Color(tint, tint, tint, 1.0)
	var lift := float(values.get("hoehe_m", 0.0))
	var size := float(values.get("rad", 1.0))
	var scale := CarRims.wheel_scale(size)
	_model.scene.position.y = lift + (scale - 1.0) * _model.model.radius()
	for i: int in _model.wheels.size():
		_model.wheels[i].scale = Vector3.ONE * scale
		_model.wheels[i].position.y = _wheel_y[i] - lift - (scale - 1.0) * _model.model.radius()
	for label: Label3D in _plates:
		var text := str(plan.get("kennzeichen", ""))
		label.text = text if not text.is_empty() else DEFAULT_PLATE
	_glow.show_color(str(plan.get("unterboden", "")))
	_parts.apply(plan)
	_rims.apply(plan, size)
	var coat := finish if plan.has("finish") else 0  # nothing extra on a car without a build
	for mat: StandardMaterial3D in _paint:
		_vinyl.apply(plan, coat, mat)
	for mat: StandardMaterial3D in _shades:
		_vinyl.apply({}, coat, mat)


## Headlights and tail lights glow, or are plain glass on a parked or sunken car.
func light(on: bool) -> void:
	for mat: StandardMaterial3D in _heads + _tails:
		mat.emission_enabled = on


## Which second paint colours are shades of the paint and how bright.
func _find_shades() -> void:
	for mat: StandardMaterial3D in _second:
		var own := mat.albedo_color
		var apart := absf(own.h - _model_paint.h)
		if minf(apart, 1.0 - apart) > SHADE_HUE:
			continue
		if minf(own.s, _model_paint.s) > SHADE_SATURATION:
			_shades[mat] = own.v / maxf(0.01, _model_paint.v)


## A private copy of surface [param s] (shared materials are copied once).
func _own(mi: MeshInstance3D, s: int, seen: Dictionary) -> StandardMaterial3D:
	var base := mi.get_surface_override_material(s) as StandardMaterial3D
	if base == null:
		base = mi.mesh.surface_get_material(s) as StandardMaterial3D
	if base == null:
		return null
	if not seen.has(base):
		seen[base] = base.duplicate() as StandardMaterial3D
	mi.set_surface_override_material(s, seen[base])
	return seen[base]


## Paint (`lack`/`lack2`), headlights (white glow without a role) and glass.
func _sort(mat: StandardMaterial3D, mi: MeshInstance3D, s: int, role: String) -> void:
	var name := mi.mesh.surface_get_material(s).resource_name
	if _model.wheels.any(func(w: Node3D) -> bool: return w.is_ancestor_of(mi) or w == mi):
		return
	if role == "lack":
		CarVinyl.place(mi, _model.scene)
		if not _paint.has(mat):
			_paint.append(mat)
			_base = mat.albedo_color
			_model_paint = (mi.mesh.surface_get_material(s) as StandardMaterial3D).albedo_color
	elif role == "lack2":
		if not _second.has(mat):
			_second.append(mat)
	elif name.begins_with("vx_glas_"):
		if not _glass.has(mat):
			_glass.append(mat)
			_glass_base.append(mat.albedo_color)
	elif name in [TAIL_MATERIAL, AMBER_MATERIAL]:
		if not _tails.has(mat):
			_tails.append(mat)
	elif role.is_empty() and name.begins_with("vx_neon_") and mat.albedo_color.s < 0.2:
		if not _heads.has(mat) and not mi.name.contains("_armaturen"):
			_heads.append(mat)


## The player's plate text on the model's plate node `Plate_Front`/`Plate_Rear` (glTF space,
## front at -z; on a tailgate it moves with it), or at the body's end when the car has none.
func _plate(scene: Node3D, end: String) -> Label3D:
	var front := end == "vorn"
	var holder := scene.find_child(PLATE_NODES[end], true, false) as Node3D
	var mid := Vector3(0.0, 0.42, _model.model.laenge_m * (-0.5 if front else 0.5))
	if holder is MeshInstance3D and (holder as MeshInstance3D).mesh != null:
		mid = (holder as MeshInstance3D).mesh.get_aabb().get_center()
	else:
		holder = scene
	if not front:
		mid = _above_hook(scene, holder, mid)
	var label := Label3D.new()
	label.name = "Kennzeichen" + end.capitalize()
	label.font = UiFonts.mono_medium()
	label.font_size = PLATE_FONT
	label.pixel_size = PLATE_SIZE.y / float(PLATE_FONT) * 0.8
	label.modulate = NeonPalette.NIGHT_SKY
	label.outline_size = 0
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var out := -1.0 if front else 1.0
	label.position = mid + Vector3(0.0, 0.0, out * 0.012)
	label.rotation.y = PI if front else 0.0
	var back := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = PLATE_SIZE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.CITY_GRADE_HIGH
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = mat
	back.mesh = quad
	back.position.z = -0.004
	label.add_child(back)
	holder.add_child(label)
	return label


## Place of the rear plate above the tow hook instead of [param mid] behind it. The blank plate of
## the model ([param holder]) goes, its place on the bumper's edge lies a little further in.
static func _above_hook(scene: Node3D, holder: Node3D, mid: Vector3) -> Vector3:
	var hook := scene.find_child(HOOK, true, false) as MeshInstance3D
	if hook == null or hook.mesh == null:
		return mid
	var lift := hook.position.y + hook.mesh.get_aabb().end.y + HOOK_GAP - mid.y
	if lift <= 0.0:
		return mid
	if holder is MeshInstance3D:
		(holder as MeshInstance3D).mesh = null
	return mid + Vector3(0.0, lift, -0.25 * lift if lift > 0.12 else 0.0)
