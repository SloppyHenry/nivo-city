extends RefCounted
## Part of map_live_run.gd: loads the map the AI built from disk, starts the game and drives
## with the W key over the bridge, past the roundabout and through the districts.

## Name, start, direction (rotation of the car follows the way there).
const LEGS := [
	["bruecke", Vector2(20, 52), Vector2(230, 52)],
	["altmarkt", Vector2(-10, 150), Vector2(-90, 150)],
	["kreisel", Vector2(-110, 50), Vector2(-185, 50)],
]


static func run(t: Object) -> void:
	await t.open_map()
	var map: Object = t.bm.map
	t.check("Karte neu geladen", map.segments.size() > 10, map.segments.size())
	t.check("Kreisverkehr überlebt das Speichern", map.plazas.size() == 1, map.plazas.size())
	t.bm.b6.request_play()
	for i: int in 1200:
		if t.bm.mode == BuildSwitch.Mode.SPIELEN and not WorldLoadScreen.is_active():
			break
		await t.frames(1)
	await t.frames(120)
	t.check("Spiel läuft", t.bm.mode == BuildSwitch.Mode.SPIELEN)
	await t.shot("spiel_start")
	var drive: Object = t.bm.get_parent().get_node("DriveController")
	t.check("Auto da", drive.car != null)
	if drive.car == null:
		return
	for leg: Array in LEGS:
		await _leg(t, drive.car, leg)
	var cars: int = t.bm._life.vehicles.vehicles.size()
	t.check("Verkehr fährt", cars > 5, cars)


static func _leg(t: Object, car: Node3D, leg: Array) -> void:
	var a: Vector2 = leg[1]
	var b: Vector2 = leg[2]
	var s := MapGeometry.nearest_street(t.bm.map, a)
	if s.is_empty():
		t.check("Straße für " + str(leg[0]), false)
		return
	var dir := (b - a).normalized()
	car.place(a, atan2(dir.x, dir.y))
	await t.frames(60)
	var e := InputEventKey.new()
	e.keycode = KEY_W
	e.physical_keycode = KEY_W
	e.pressed = true
	Input.parse_input_event(e)
	var far := 0.0
	var top := -INF
	for i: int in 420:
		await t.frames(1)
		var p := Vector2(car.global_position.x, car.global_position.z)
		far = maxf(far, p.distance_to(a))
		top = maxf(top, car.global_position.y)
		if i == 200:
			t.root.get_texture().get_image().save_png("res://.tmp/shots/ml_fahrt_%s.png" % leg[0])
		if p.distance_to(a) > a.distance_to(b):
			break
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	t.check("Fahrt " + str(leg[0]), far > 40.0, "%.0f m, höchster Punkt %.1f m" % [far, top])
	await t.shot("ziel_" + str(leg[0]), 20)
