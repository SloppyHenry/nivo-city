class_name CarLight
extends MultiMeshInstance3D
## Light of all cars near the camera on roads, walls, figures and other cars, and the soft glow
## around their lamps: hands the cars to the shaders (`car_light.gdshaderinc`) every frame. Rust
## knows what is lit on the AI cars and puts the texture together (`CarLightNative`).

const NATIVE := &"CarLightNative"
const GLOW: Shader = preload("res://assets/shaders/car_glow.gdshader")
const GLOBAL_GRID := &"car_light_grid"
const GLOBAL_CARS := &"car_lights"
## Nodes that draw the patches of light the shaders replace.
const PATCHES := &"car_light_patches"
## People who cast a shadow in the beams, besides the citizens.
const FIGURES := &"car_light_figures"
## Seconds between two looks for citizens nearby, and how far beyond the range they count (m).
const LOOK_EVERY := 0.25
const LOOK_MARGIN := 15.0
## Farther away nobody looks for shadows (m).
const FIGURES_TO := 45.0
## Lamps per car as in the glow shader.
const LAMPS := 9

## Off: light volumes and patches instead ([method follow_settings]).
static var enabled := false
static var _sources: Array[CarLightSource] = []

var traffic: VehicleTraffic
var _texture: ImageTexture
var _time := 0.0
## Citizens around the camera as of the last look; they may be gone by now.
var _near: Array[Citizen] = []
var _next_look := 0.0
## On the dark road the pure blue would only look navy.
var _blue := NeonPalette.BLUE_LIGHT.lerp(NeonPalette.NEON_CYAN, 0.35)
var _colors := PackedColorArray([NeonPalette.TAILLIGHT, NeonPalette.SIGNAL_YELLOW, _blue])


## Lets [param body] stand in the light of the cars.
static func figure(body: Node3D) -> Node3D:
	body.add_to_group(FIGURES)
	return body


static func use(on: bool, tree: SceneTree) -> void:
	enabled = on
	for node: Node in tree.get_nodes_in_group(PATCHES):
		(node as Node3D).visible = not on
	StreetLight.hang()
	if not on:
		RenderingServer.global_shader_parameter_set(GLOBAL_GRID, Vector4.ZERO)


## On unless the option `light_quality` is at its lowest; changes with it.
static func follow_settings() -> void:
	if not Settings.changed.is_connected(_on_settings):
		Settings.changed.connect(_on_settings)
	_on_settings(&"graphics")


static func wanted(quality: SettingsOptions.Quality) -> bool:
	return quality != SettingsOptions.Quality.LOW


static func _on_settings(section: StringName) -> void:
	var on := wanted(Settings.data.graphics.light_quality)
	if section == &"graphics" and on != enabled:
		use(on, Engine.get_main_loop() as SceneTree)


## [param node] draws a patch of light the shaders replace.
static func replaces(node: Node3D) -> void:
	node.add_to_group(PATCHES)
	node.visible = not enabled


static func add(source: CarLightSource) -> void:
	_sources.append(source)


static func remove(source: CarLightSource) -> void:
	_sources.erase(source)


func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic
	name = "CarLight"
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = GLOW
	quad.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	# The lamps find their places themselves, so nothing may be culled by the quads.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	visible = false
	follow_settings()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(GLOBAL_GRID, Vector4.ZERO)


func _process(delta: float) -> void:
	_time += delta
	visible = enabled and ClassDB.class_exists(NATIVE)
	var cam := get_viewport().get_camera_3d()
	if not visible or cam == null:
		return
	var rows := _traffic_rows()
	for source: CarLightSource in _sources:
		if source.is_visible_in_tree():
			rows.append_array(source.row())
	_hand_over(rows, cam.global_position)


func _hand_over(rows: PackedFloat32Array, eye: Vector3) -> void:
	var data: PackedByteArray = ClassDB.class_call_static(
		NATIVE, &"pack", rows, eye, _colors, _figures(eye), _time
	)
	var wide := ClassDB.class_get_integer_constant(NATIVE, &"WIDTH")
	var high := ClassDB.class_get_integer_constant(NATIVE, &"HEIGHT")
	var image := Image.create_from_data(wide, high, false, Image.FORMAT_RGBAF, data)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set(GLOBAL_CARS, _texture.get_rid())
	else:
		_texture.update(image)
	var grid: Vector3 = ClassDB.class_call_static(NATIVE, &"grid", eye)
	RenderingServer.global_shader_parameter_set(GLOBAL_GRID, Vector4(grid.x, grid.y, grid.z, 0.0))
	var most := ClassDB.class_get_integer_constant(NATIVE, &"CARS")
	var count := mini(rows.size() / ClassDB.class_get_integer_constant(NATIVE, &"ROW"), most)
	if multimesh.instance_count != most * LAMPS:
		multimesh.instance_count = most * LAMPS
		for i: int in multimesh.instance_count:
			multimesh.set_instance_transform(i, Transform3D.IDENTITY)
	multimesh.visible_instance_count = count * LAMPS


func _figures(eye: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for node: Node in get_tree().get_nodes_in_group(FIGURES):
		var at := (node as Node3D).global_position
		if (node as Node3D).is_visible_in_tree() and at.distance_to(eye) < FIGURES_TO:
			out.append(at)
	_look_around(eye)
	for i: int in _near.size():
		if is_instance_valid(_near[i]) and _near[i].visible:
			var at := _near[i].global_position
			if at.distance_to(eye) < FIGURES_TO:
				out.append(at)
	return out


## Picks the citizens who may come into the beams: now and then only, as a city has hundreds.
func _look_around(eye: Vector3) -> void:
	if _time < _next_look and _time >= _next_look - LOOK_EVERY:
		return
	_next_look = _time + LOOK_EVERY
	_near.clear()
	var life := traffic.get_parent() as CityLife if traffic != null else null
	if life == null or life.citizens == null:
		return
	for one: Citizen in life.citizens.citizens:
		if one.global_position.distance_to(eye) < FIGURES_TO + LOOK_MARGIN:
			_near.append(one)


## The AI cars: from the simulation, or as the host tells them.
func _traffic_rows() -> PackedFloat32Array:
	if traffic == null:
		return PackedFloat32Array()
	if traffic.sim != null and not traffic.mirrored:
		return traffic.sim.call(&"light_rows", traffic.native_state, traffic.global_transform)
	var rows := PackedFloat32Array()
	var flags := CarSignals.of(traffic).flags
	for i: int in traffic.vehicles.size():
		var car := traffic.vehicles[i]
		if car.visible:
			rows.append_array(_row_of(car, flags[i] if i < flags.size() else 0))
	return rows


static func _row_of(car: Vehicle, flags: int) -> PackedFloat32Array:
	var lamps := VehicleLights.car_lamps(car)
	var lit := CarLightSource.signs_of(flags)
	var brake := flags & TrafficCodec.BRAKE != 0 or car.driver.braking
	return CarLightSource.pack(
		car.global_transform, lamps, car.half_length(), NeonPalette.HEADLIGHT, brake, lit
	)
