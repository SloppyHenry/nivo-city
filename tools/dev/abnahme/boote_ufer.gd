extends RefCounted
## Part of boote_test.gd: every berth in turn, in from the bank with E, from the third one on
## against the bank or quay wall under power, and out again at the bank, not into deep water.
## Untyped (--script).

## Water a figure still stands in at the bank (m), as in the exit rule of the boats.
const SHALLOW := 0.5


static func run(test: Object, boats: Array) -> void:
	for boat: Node3D in boats:
		await _in_and_out(test, boat)


static func _in_and_out(test: Object, boat: Node3D) -> void:
	var what := "Liegeplatz %d" % boat.get("nr")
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
	test.call(
		"check", what + " hinaus am Ufer", ok, "%s im Wasser %.2f m" % [figure.position, under]
	)
