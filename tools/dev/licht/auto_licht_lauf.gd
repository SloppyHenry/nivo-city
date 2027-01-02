extends "res://tools/dev/licht/gehweg_licht_lauf.gd"
## Sequence for [code]auto_licht.gd[/code]: a few cars put on a lane stand still for the pictures,
## then the traffic of the city for the time a frame takes.

const SHOTS := "user://auto_licht/"
## Turns of the blue light per second, as in Rust.
const TURN_HZ := 1.1
const WHITE := Color(0.85, 0.85, 0.85)
const RED := Color(0.75, 0.1, 0.08)
const YELLOW := Color(0.9, 0.65, 0.1)

var _stage: Node3D
var _life: CityLife
var _cars: Dictionary[String, Node3D] = {}


func start(_args: PackedStringArray = []) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not await _boot():
		print("GEHWEG: Welt nicht bereit")
		return
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.05
	_modes.avatar.get_parent().add_child(_cam)
	_modes.put(PLACE, 0.0, 1)
	await _wait(12.0)
	_life = get_tree().current_scene.find_children("*", "CityLife", true, false)[0] as CityLife
	var lane := _lane()
	print("GEHWEG: Spur bei %s" % lane.origin)
	_stage = Node3D.new()
	_modes.avatar.get_parent().add_child(_stage)
	_stage.global_transform = lane
	_modes.put(Vector2(lane.origin.x, lane.origin.z) + Vector2(0.0, 30.0), 0.0, 1)
	_put_cars()
	await _wait(6.0)
	for sky: String in WEATHER:
		WeatherView.forced = sky
		await _wait(8.0)
		await _shoot(sky)
	print("GEHWEG FERTIG")


## Both kinds of light with the same street: the city stands still meanwhile.
func _shoot(sky: String) -> void:
	# The world only follows a new camera while it runs.
	_look(_spots()["eigen"])
	await _wait(2.0)
	await _no_flash()
	get_tree().paused = true
	var light := _life.find_children("*", "CarLight", true, false)
	light.append_array(_life.find_children("*", "VehicleLights", true, false))
	for node: Node in light:
		node.process_mode = Node.PROCESS_MODE_ALWAYS
	StreetLight.use(true, get_tree())
	for on: bool in [false, true]:
		CarLight.use(on, get_tree())
		_old_blue(not on)
		await _wait(1.0)
		for view: String in _spots():
			await _picture(_spots()[view], "%s_%s_%s" % [view, sky, "neu" if on else "jetzt"])
	await _turning(light[0] as CarLight, sky)
	CarLight.use(false, get_tree())
	get_tree().paused = false


## The blue light in both drafts at three moments of a turn.
func _turning(light: CarLight, sky: String) -> void:
	light.set_process(false)
	for beams: bool in [false, true]:
		CarLight.blue_beams = beams
		for moment: int in 3:
			light.set(&"_time", moment / 6.0 / TURN_HZ)
			light.call(&"_process", 0.0)
			var draft := "strahl" if beams else "breit"
			await _picture(_spots()["einsatz"], "blau_%s_%s_%d" % [sky, draft, moment])
	CarLight.blue_beams = false
	light.set_process(true)


## Middle of the longest lane near [constant PLACE], +z ahead.
func _lane() -> Transform3D:
	var net := _life.router.net
	var best := Transform3D.IDENTITY
	var longest := 0.0
	for i: int in net.pieces.size():
		var piece := net.pieces[i]
		var mid := net.point_at(i, piece.length * 0.5)
		if piece.kind != LaneNet.Kind.LANE or Vector2(mid.x, mid.z).distance_to(PLACE) > 70.0:
			continue
		if piece.length > longest:
			longest = piece.length
			var ahead := net.heading_at(i, piece.length * 0.5)
			best = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.y)), mid)
	return best


func _put_cars() -> void:
	_car("eigen", VehicleModels.PLAYER_TYPE, Transform3D.IDENTITY, NeonPalette.NEON_CYAN)
	_car("vorn", &"car_city_taxi", _at(0.0, 11.0), WHITE)
	_car("gegen", &"car_ev_sedan", _at(3.4, 16.0, PI), RED)
	_car("bus", &"util_delivery_van", _at(3.4, 30.0, PI), WHITE)
	_car("wand", &"car_hatchback", _at(-5.5, -14.0, -PI * 0.5), YELLOW)
	_car("einsatz", &"emg_police_patrol", _at(0.0, -24.0), WHITE)
	for id: String in ["vorn", "einsatz"]:
		(_cars[id].get_node("Licht") as PlayerCarLights).set_braking(id == "vorn")
	(_cars["eigen"].get_node("Licht") as PlayerCarLights).set_steer(1.0)
	(_cars["einsatz"].get_node("Licht") as PlayerCarLights).source.signs = CarLightSource.BLUE


func _at(side: float, ahead: float, turned := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, turned), Vector3(side, 0.0, ahead))


func _car(id: String, typ: StringName, at: Transform3D, color: Color) -> void:
	var car := Node3D.new()
	_stage.add_child(car)
	car.transform = at
	var parts := PlayerCarModel.new()
	parts.build(car, color, typ)
	parts.braking = id == "vorn"
	for lamp: Node3D in parts.brake_lights:
		lamp.visible = parts.braking
	car.add_child(PlayerCarLights.build_spot(parts.light_pos(Vector3(0.0, 0.7, 1.9))))
	var lights := PlayerCarLights.new()
	lights.name = "Licht"
	car.add_child(lights)
	lights.setup(parts.model)
	_cars[id] = car
	_life.vehicles.extra_origins.append(car.global_position)
	_life.vehicles.extra_obstacles.append(Vector2(car.global_position.x, car.global_position.z))


## The blue light as [CarSignals] shows it on AI cars.
func _old_blue(on: bool) -> void:
	var lamp := _cars["einsatz"].get_node_or_null(^"Blau") as OmniLight3D
	if lamp == null:
		lamp = OmniLight3D.new()
		lamp.name = "Blau"
		lamp.omni_range = CarSignals.LAMP_RANGE
		lamp.light_energy = CarSignals.LAMP_ENERGY
		lamp.light_color = NeonPalette.NEON_CYAN
		lamp.position.y = CarSignals.LAMP_Y
		_cars["einsatz"].add_child(lamp)
	lamp.visible = on


func _spots() -> Dictionary:
	var xf := _stage.global_transform
	return {
		"eigen": [xf * Vector3(0.0, 2.6, -6.5), xf * Vector3(0.0, 0.6, 6.0)],
		"gegen": [xf * Vector3(0.6, 1.7, 1.0), xf * Vector3(2.8, 0.7, 16.0)],
		"wand": [xf * Vector3(-1.0, 2.6, -20.5), xf * Vector3(-9.0, 1.0, -13.5)],
		"brems": [xf * Vector3(1.6, 1.5, 3.5), xf * Vector3(0.0, 0.3, 10.0)],
		"einsatz": [xf * Vector3(3.6, 2.2, -31.0), xf * Vector3(0.0, 0.8, -23.0)],
		"strasse": [xf * Vector3(-1.5, 7.0, -12.0), xf * Vector3(1.0, 0.0, 22.0)],
	}


func _save(label: String) -> void:
	get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")
