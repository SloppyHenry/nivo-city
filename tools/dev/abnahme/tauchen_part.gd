extends RefCounted
## Diving gear in the river (schwimmen_test.gd, argument `tauchen`): scooter at the surface and
## below with its speed, lamp with tank and fins below, everything stowed on land again.

const PART := preload("res://tools/dev/abnahme/schwimmen_part.gd")
const START := Vector2(-20, -468)


static func run(test: Object, modes: Node) -> void:
	await _wear(test, modes, "neopren_lang", ["tauchermaske", "tauchflasche", "flossen"])
	await _wear_scooter(test, modes)
	await _wear(
		test, modes, "bade_shorts", ["tauchermaske", "tauchflasche", "flossen", "tauchlampe"]
	)
	await _lamp(test, modes.get("avatar"))


## Dresses the figure and lets it walk into the river until it swims.
static func _wear(test: Object, modes: Node, outfit: String, worn: Array) -> void:
	modes.call("put", START, PI, 1)
	await test.call("_frames", 30)
	var a: Node3D = modes.get("avatar")
	_dress(a, outfit, worn)
	await test.call("_shot_side", a, "tauchen_%s_land" % outfit)
	var swims := func(n: Node3D) -> bool: return PART.posture(n) == 2
	var swam: bool = await PART.walk(test, a, false, 25.0, swims)
	test.call("check", "%s: schwimmt" % outfit, swam, PART.line(a))
	await PART.walk(test, a, false, 6.0, func(_n: Node3D) -> bool: return false)


static func _dress(a: Node3D, outfit: String, worn: Array) -> void:
	var body: Avatar = a.get("body")
	var cfg := body.config.duplicate(true) as AvatarConfig
	cfg.v2_outfit = outfit
	cfg.accessories.assign(worn)
	body.apply(cfg)


static func _wear_scooter(test: Object, modes: Node) -> void:
	var a: Node3D = modes.get("avatar")
	var before: float = await _speed(test, a)
	_dress(a, "neopren_lang", ["tauchermaske", "tauchflasche", "flossen", "unterwasser_scooter"])
	await test.call("_frames", 5)
	await PART.clip_shot(test, a, &"Scooter_Idle", 0.5, "tauchen_scooter_stehend")
	var towed: float = await _speed(test, a)
	var info := "%.2f statt %.2f m/s" % [towed, before]
	test.call("check", "Scooter zieht schneller", towed > before * 1.5, info)
	PART.press("vor", true, false)
	await test.call("_frames", 20)
	await PART.clip_shot(test, a, &"Scooter_Surface", 0.4, "tauchen_scooter_oben")
	PART.press("ab", true, false)
	await test.call("_frames", 40)
	await PART.clip_shot(test, a, &"Scooter_Dive", 0.4, "tauchen_scooter_unten")
	await test.call("_shot_play", a, "tauchen_scooter_spiel")
	PART.press("ab", false, false)
	PART.press("vor", false, false)
	await test.call("_frames", 10)


static func _lamp(test: Object, a: Node3D) -> void:
	PART.press("ab", true, false)
	await test.call("_frames", 100)
	PART.press("vor", true, false)
	await PART.clip_shot(test, a, &"Lamp_Dive", 0.5, "tauchen_lampe")
	await test.call("_shot_play", a, "tauchen_lampe_spiel")
	PART.press("ab", false, false)
	PART.press("vor", false, false)


## Speed over ground while swimming ahead (m/s).
static func _speed(test: Object, a: Node3D) -> float:
	PART.press("vor", true, false)
	await test.call("_frames", 30)
	var from := a.position
	var t0 := Time.get_ticks_usec()
	await test.call("_frames", 60)
	var secs := (Time.get_ticks_usec() - t0) / 1000000.0
	PART.press("vor", false, false)
	var way := Vector2(a.position.x - from.x, a.position.z - from.z).length()
	await test.call("_frames", 30)
	return way / secs
