extends RefCounted
## Part of boote_test.gd: every berth in turn, in from the bank with E, from the third one on
## against the bank or quay wall under power, and out again at the bank, not into deep water.
## Untyped (--script).

## Water a figure still stands in at the bank (m), as in the exit rule of the boats.
const SHALLOW := 0.5
## Berth at the quay wall whose pictures are kept (Neontal: Uferstraße Mitte).
const QUAY := 4


static func run(test: Object, boats: Array) -> void:
	for boat: Node3D in boats:
		await _in_and_out(test, boat)


static func _in_and_out(test: Object, boat: Node3D) -> void:
	var what := "Liegeplatz %d" % boat.get("nr")
	load("res://tools/dev/abnahme/boote_wasser.gd").call("open_sky", test, boat)
	var physics: Object = boat.get("physics")
	var bank: Vector3 = physics.call("exit_spot", Vector2(0.35, 0.3))
	test.call("_stand", Vector2(bank.x, bank.y))
	await test.call("_frames", 60)
	await test.call("_tap", KEY_E)
	var modes: Node = test.call("_modes")
	await test.call("_until", func() -> bool: return int(modes.get("mode")) == 4, 3.0)
	test.call("check", what + " hinein", int(modes.get("mode")) == 4, "%s" % boat.position)
	await test.call("_frames", 30)
	if int(boat.get("nr")) > 1:
		await _against_bank(test, boat, Vector2(bank.x, bank.y))
	await test.call("_tap", KEY_E)
	await test.call("_frames", 60)
	var figure: Node3D = modes.get("avatar")
	if int(modes.get("mode")) != 1 or figure == null:
		test.call("check", what + " hinaus", false, "")
		return
	var under: float = float(boat.get("level")) - figure.position.y
	var ok := bank.z == 1.0 and under <= SHALLOW + 0.05
	var query: GDScript = load("res://src/world/terrain/water/water_query.gd")
	var wet: bool = query.call("at", figure.position).call("wet")
	var info := [figure.position, under, wet]
	test.call("check", what + " hinaus am Ufer", ok, "%s im Wasser %.2f m, nass=%s" % info)
	if int(boat.get("nr")) == QUAY:
		await test.call("_side", boat, "kaimauer_ausgestiegen", Vector3(7, 4.0, 7))


## Throttle and wheel towards the bank until the hull lies against it; it must still fit there.
static func _against_bank(test: Object, boat: Node3D, bank: Vector2) -> void:
	var physics: Object = boat.get("physics")
	var from: Vector2 = physics.get("position")
	var yaw: float = physics.get("yaw")
	var left := (bank - from).dot(Vector2(cos(yaw), -sin(yaw))) > 0.0
	var wheel := KEY_A if left else KEY_D
	test.call("_key", KEY_W, true)
	test.call("_key", wheel, true)
	await test.call("_wait", 2.5)
	test.call("_key", wheel, false)
	test.call("_key", KEY_W, false)
	await test.call("_wait", 1.5)
	var at: Vector2 = physics.get("position")
	var free: bool = physics.call("fits", at, physics.get("yaw"))
	var what := "Liegeplatz %d gegen das Ufer, Rumpf frei" % boat.get("nr")
	test.call("check", what, free, "%s, %.1f m gefahren" % [at, at.distance_to(from)])
	if int(boat.get("nr")) == QUAY:
		await test.call("_side", boat, "kaimauer", Vector3(7, 4.0, 7))
