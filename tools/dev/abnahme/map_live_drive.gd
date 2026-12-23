extends RefCounted
## Part of map_live_run.gd: loads the map the AI built from disk, starts the game and drives
## with the W key from the player start over the bridge; then "Hier starten" (Shift+B) in
## front of the roundabout and through it. The car only goes straight on: traffic in its way can
## end a drive early.

const STUCK := 30000


static func run(t: Object) -> void:
	await t.open_map()
	var map: Object = t.bm.map
	t.check("Karte neu geladen", map.segments.size() > 10, map.segments.size())
	t.bm.b6.request_play()
	await _wait_for_game(t)
	t.check("Spiel läuft", t.bm.mode == BuildSwitch.Mode.SPIELEN)
	await t.shot("spiel_start")
	var car: Node3D = t.bm.get_parent().get_node("DriveController").car
	t.check("Auto da", car != null)
	if car == null or map.plazas.is_empty():
		return
	var far: Array = await _drive(t, car, "bruecke", 230.0)
	t.check("Fahrt über die Brücke", far[0] > 200.0, "%.0f m, bis %.1f m hoch" % far)
	var cars: int = t.bm._life.vehicles.vehicles.size()
	t.check("Verkehr fährt", cars > 5, cars)
	await _roundabout(t, map.plazas[0])


static func _wait_for_game(t: Object) -> void:
	for i: int in 1200:
		if t.bm.mode == BuildSwitch.Mode.SPIELEN and not WorldLoadScreen.is_active():
			break
		await t.frames(1)
	await t.frames(60)


static func _roundabout(t: Object, p: Dictionary) -> void:
	var c := Vector2(float(p["x"]), float(p["z"]))
	t.bm.enter_build()
	await t.frames(30)
	t.bm.cam.jump_to(c + Vector2(55.0, 0.0), 120.0)
	await t.frames(5)
	await t.key(KEY_B, true)
	await _wait_for_game(t)
	var car: Node3D = t.bm.get_parent().get_node("DriveController").car
	t.check("Hier starten am Kreisverkehr", car != null)
	if car == null:
		return
	car.place(Vector2(car.physics.position) + Vector2(0.0, -2.0), -PI / 2.0)
	var far: Array = await _drive(t, car, "kreisverkehr", 90.0)
	t.check("Fahrt durch den Kreisverkehr", far[0] > 75.0, "%.0f m, bis %.1f m hoch" % far)


## Holds W for [param goal] m or until the car makes no way for [constant STUCK] ms;
## [distance, highest point]. Half resolution, so that a slow renderer gets there too.
static func _drive(t: Object, car: Node3D, name: String, goal: float) -> Array:
	var from: Vector2 = car.physics.position
	var e := InputEventKey.new()
	e.keycode = KEY_W
	e.physical_keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	var far := 0.0
	var top := 0.0
	var until := Time.get_ticks_msec() + STUCK
	t.root.scaling_3d_scale = 0.5
	var shots := 0
	while Time.get_ticks_msec() < until and far < goal:
		await t.frames(1)
		var now := from.distance_to(car.physics.position)
		if now > far + 1.0:
			far = now
			until = Time.get_ticks_msec() + STUCK
		top = maxf(top, car.global_position.y)
		if far > goal * (0.4 + 0.25 * shots):
			shots += 1
			await t.shot("fahrt_%s_%d" % [name, shots], 1)
	t.root.scaling_3d_scale = 1.0
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	return [far, top]
