extends Node
## Sequence for [code]traffic_wheels.gd[/code].

const OUT := "res://tools/dev/fahrzeuge/shots"
const TYPES: Array[StringName] = [
	&"car_city_suv", &"util_delivery_van", &"car_hatchback", &"car_city_taxi"
]

var _cam := Camera3D.new()
var _car: Vehicle = null


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var life := await _boot()
	if life == null:
		print("RAEDER FEHLER: Welt nicht bereit")
		return
	# The world renders in its own viewport: the camera belongs next to the cars.
	life.add_child(_cam)
	_cam.fov = 50.0
	print("RAEDER mirrored=%s autos=%d" % [life.vehicles.mirrored, life.vehicles.vehicles.size()])
	for weather: String in ["klar", "schnee"]:
		WeatherView.forced = weather
		await get_tree().create_timer(6.0).timeout
		print("RAEDER Wetter ", weather)
		for typ: StringName in TYPES:
			await _look(life.vehicles, typ, weather)
	print("RAEDER fertig")


func _look(traffic: VehicleTraffic, typ: StringName, weather: String) -> void:
	_car = _moving(traffic, typ)
	if _car == null:
		print("RAEDER kein ", typ)
		return
	_cam.make_current()
	for k: int in 2:
		var spin := _car.wheel_spin
		await get_tree().create_timer(0.7).timeout
		_report(typ, spin)
		var img := get_viewport().get_texture().get_image()
		var file := "%s/verkehr_%s_%s_%d.png" % [OUT, weather, typ, k]
		img.save_png(ProjectSettings.globalize_path(file))


func _boot() -> CityLife:
	var t_end := Time.get_ticks_msec() + 300000
	while Time.get_ticks_msec() < t_end:
		await get_tree().create_timer(0.5).timeout
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active():
			continue
		var life := w.find_child("CityLife", true, false) as CityLife
		if life != null and life.vehicles != null and life.vehicles.vehicles.size() > 20:
			await get_tree().create_timer(4.0).timeout
			return life
	return null


## A car of [param typ] that is driving (else any visible one).
func _moving(traffic: VehicleTraffic, typ: StringName) -> Vehicle:
	var found: Vehicle = null
	for v: Vehicle in traffic.vehicles:
		if v.typ == typ and v.visible:
			found = v
			if v.driver.speed > 3.0:
				return v
	return found


func _process(_delta: float) -> void:
	if is_instance_valid(_car):
		var at := _car.global_position
		_cam.global_position = at + _car.global_basis * Vector3(6.0, 1.6, 6.5)
		_cam.look_at(at + Vector3.UP * 0.8)


func _report(typ: StringName, spin: float) -> void:
	var batch: MultiMeshInstance3D = get_tree().current_scene.find_child(
		"Raeder_%s" % typ, true, false
	)
	if batch == null:
		print("RAEDER %s: kein Stapel" % typ)
		return
	var mm := batch.multimesh
	var bad := 0
	for f: float in mm.buffer:
		bad += int(not is_finite(f))
	print(
		(
			"RAEDER %s an=%s n=%d/%d kaputt=%d aabb=%s spin %.2f->%.2f lenk=%.2f v=%.1f"
			% [
				typ,
				batch.is_visible_in_tree(),
				mm.visible_instance_count,
				mm.instance_count,
				bad,
				mm.get_aabb(),
				spin,
				_car.wheel_spin,
				_car.steer_angle,
				_car.driver.speed
			]
		)
	)
	var wheel := VehicleWheels.wheel_transform(_car.model, 0, 0.0).origin
	print("   Auto %s Rad %s" % [_car.global_position, _car.global_transform * wheel])
