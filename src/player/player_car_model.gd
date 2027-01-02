class_name PlayerCarModel
extends RefCounted
## The player car's GLB scene (the type of the taken-over car, by default
## [constant VehicleModels.PLAYER_TYPE]) and its
## moving parts: wheels roll and steer, steering wheel and speedometer follow,
## brake light and indicators switch. Display only; the driving is [CarPhysics].

## Steering wheel turn at full lock (README: 450°).
const WHEEL_MAX_DEG: float = 450.0
## Indicator rhythm in s and the steering input from which it blinks.
const BLINK_S: float = 0.7
const BLINK_STEER: float = 0.5
## Farther from the camera than this (m) the interior is not drawn.
const INTERIOR_RANGE: float = 30.0
## Meta of the car node that leads to this model ([method CarPlunge.light]).
const LAMPS := &"lampen"
## Speed (m/s) to km/h for the speedometer needle.
const KMH: float = 3.6
## Imported GLB lights (underglow): Blender watts are far too bright in Godot.
const GLB_LIGHT_ENERGY: float = 1.5
const GLB_LIGHT_RANGE: float = 3.0

## Model data and the GLB scene (turned so its front faces +z).
var model: VehicleModels.Model = null
var scene: Node3D = null
## Last controls (for brake light and indicators).
var braking: bool = false
var steer_input: float = 0.0
## Moving parts of the GLB (null if the model lacks one).
var wheels: Array[Node3D] = []
## Height of each wheel without the body's lean; empty = read again.
var _wheel_rest: Array[float] = []
var steering: Node3D = null
var brake_lights: Array[Node3D] = []
var _blink_l: Array[Node3D] = []
var _blink_r: Array[Node3D] = []
var _needle: Node3D = null
var _needle_meta: Dictionary = {}
## Wheel roll angle and indicator clock.
var _spin: float = 0.0
## Tuned look ([CarLook]); set up by [method build].
var look: CarLook = null
var _blink_t: float = 0.0


## Brake light: brake key, or throttle against the direction of travel.
static func is_braking(brake: bool, throttle: float, speed_before: float) -> bool:
	return (
		brake
		or (throttle != 0.0 and speed_before != 0.0 and signf(throttle) != signf(speed_before))
	)


## Loads the GLB scene of [param typ] under [param car], paints the `lack` role and finds
## the moving parts. Sets the phone anchor meta `handy_anker` on [param car].
func build(car: Node3D, color: Color, typ: StringName = VehicleModels.PLAYER_TYPE) -> void:
	if typ == &"" or VehicleModels.model(typ) == null:
		typ = VehicleModels.PLAYER_TYPE
	model = VehicleModels.model(typ)
	scene = VehicleModels.instantiate(typ)
	scene.name = "Modell"
	scene.rotation.y = PI
	car.add_child(scene)
	if VehicleModels.paintable(typ, scene):
		_paint(VehicleModels.light_roles(scene), VehicleParts.paint_of(color))
	_tame_lights()
	for far: Node3D in _parts("_fern"):
		far.visible = false
	_limit_interior()
	for part: Node in scene.find_children("*" + VehicleModels.WHEEL_MARK + "*", "Node3D"):
		wheels.append(part as Node3D)
	steering = GlbMeta.find_part(scene, "_lenkrad")
	brake_lights = _parts("_bremslicht")
	if brake_lights.is_empty():
		brake_lights.append(_fallback_brake(car))
	_blink_l = _parts("_blinker_l")
	_blink_r = _parts("_blinker_r")
	_needle = GlbMeta.find_part(scene, "_zeiger_tacho")
	if _needle != null:
		_needle_meta = GlbMeta.extras(_needle)
	car.set_meta(&"handy_anker", model.handy_anker)
	car.set_meta(LAMPS, self)
	look = CarLook.new()
	look.setup(self, car)
	SnowShelter.skip(car)
	LampLight.lay_on(scene)
	_show_lights()


## Shows build plan [param plan] ([TuningRules]); {} = factory.
func show_plan(plan: Dictionary) -> void:
	if look != null:
		look.apply(plan, TuningRules.values(plan))
		_wheel_rest.clear()
		LampLight.lay_on(scene)


## All parts of the scene whose name ends with [param suffix].
func _parts(suffix: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for part: Node in scene.find_children("*" + suffix, "MeshInstance3D", true, false):
		out.append(part as Node3D)
	return out


## The interior is drawn only near the camera and casts no shadow of its own.
func _limit_interior() -> void:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if BusModels.skipped(mi, scene):
			mi.visibility_range_end = INTERIOR_RANGE
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Caps the GLB's own lights to a soft glow without shadows.
func _tame_lights() -> void:
	tame_lights(scene)


## Caps the lights inside any GLB scene [param root]: Blender exports watts
## (thousands), which flood the whole picture with white in Godot.
static func tame_lights(root: Node) -> void:
	for light: Light3D in root.find_children("*", "Light3D", true, false):
		light.light_energy = minf(light.light_energy, GLB_LIGHT_ENERGY)
		light.shadow_enabled = false
		if light is OmniLight3D:
			(light as OmniLight3D).omni_range = minf(
				(light as OmniLight3D).omni_range, GLB_LIGHT_RANGE
			)


## Duplicates every `lack` material and sets the paint colour.
func _paint(roles: Dictionary, paint: Color) -> void:
	var done: Dictionary = {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or str(roles.get(mat.resource_name, "")) != "lack":
				continue
			if not done.has(mat):
				var copy := mat.duplicate() as StandardMaterial3D
				copy.albedo_color = paint
				done[mat] = copy
			mi.set_surface_override_material(s, done[mat])


## A brake light bar at the rear for models without a `bremslicht` part.
func _fallback_brake(car: Node3D) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.name = "Bremslicht"
	var box := BoxMesh.new()
	box.size = VehicleModels.BRAKE_FALLBACK_SIZE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.TAILLIGHT
	mat.emission_enabled = true
	mat.emission = NeonPalette.TAILLIGHT
	mat.emission_energy_multiplier = VehicleParts.TAILLIGHT_ENERGY * 2.0
	box.material = mat
	mi.mesh = box
	mi.position = model.bremslicht_m
	car.add_child(mi)
	return mi


## Headlight position: middle of the model's headlights, else [param fallback].
func light_pos(fallback: Vector3) -> Vector3:
	if model == null or model.scheinwerfer_m.is_empty():
		return fallback
	var sum := Vector3.ZERO
	for p: Vector3 in model.scheinwerfer_m:
		sum += p
	return sum / float(model.scheinwerfer_m.size())


## Wheels, steering wheel, needle, brake light and indicators for this frame.
func animate(physics: CarPhysics, delta: float) -> void:
	_spin = fmod(_spin - physics.speed * delta / maxf(0.1, model.radius()), TAU)
	for w: Node3D in wheels:
		var steer := 0.0
		if w.name.contains(VehicleModels.WHEEL_MARK + "v"):
			steer = -physics.steer_angle
		w.rotation = Vector3(_spin, steer, 0.0)
	if look != null:
		look.turn_rims(-physics.speed / maxf(0.1, model.radius()), _spin, delta)
	_ground_wheels(physics.springs())
	if steering != null:
		# Left lock (negative angle) turns the wheel counter-clockwise for the driver.
		var norm := -physics.steer_angle / CarPhysics.MAX_STEER
		steering.rotation.z = norm * deg_to_rad(WHEEL_MAX_DEG)
	if _needle != null:
		var top := float(_needle_meta.get("max_wert", 160.0))
		var lo := float(_needle_meta.get("winkel_min_grad", 120.0))
		var hi := float(_needle_meta.get("winkel_max_grad", -120.0))
		var kmh := absf(physics.speed) * KMH
		_needle.rotation.z = deg_to_rad(lerpf(lo, hi, clampf(kmh / top, 0.0, 1.0)))
	_blink_t = fmod(_blink_t + delta, BLINK_S)
	_show_lights()


## The body leans on its springs ([param lean]: rotation.x, rotation.z), the wheels stay on
## the road: each moves up or down against the lean.
func _ground_wheels(lean: Vector2) -> void:
	if _wheel_rest.size() != wheels.size():
		_wheel_rest.clear()
		for w: Node3D in wheels:
			_wheel_rest.append(w.position.y)
	for i: int in wheels.size():
		var at := VehicleModels.to_car(GlbFlattener._relative(wheels[i], scene).origin)
		wheels[i].position.y = _wheel_rest[i] + at.z * lean.x - at.x * lean.y


## Brake light while braking; indicator on the steering side blinks.
func _show_lights() -> void:
	for part: Node3D in brake_lights:
		part.visible = braking
	var on := _blink_t < BLINK_S * 0.5
	for part: Node3D in _blink_l:
		part.visible = steer_input < -BLINK_STEER and on
	for part: Node3D in _blink_r:
		part.visible = steer_input > BLINK_STEER and on


## All lamps of a car in use, or none on one that is parked or sunk.
func light(on: bool) -> void:
	look.light(on)
	if not on:
		braking = false
		steer_input = 0.0
		_show_lights()


## Both indicators on or off (a parked car: found again, locked).
func hazard(on: bool) -> void:
	for blink: Node3D in _blink_l + _blink_r:
		blink.visible = on
