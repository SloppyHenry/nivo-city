extends RefCounted
## Acceptance (wellen_test `editor`): a car-sized body circling 30 s in the harbour basin of the
## test map, reported to the water like a car; picture and highest field height at the end.

const PART := preload("res://tools/dev/abnahme/wellen_part.gd")
## Deep water around here (found without a window for the boats); circle radius, speed.
const NEAR := Vector2(206, -14)
const RADIUS := 4.0
const SPEED := 2.0
const SECS := 30.0


## Middle of a circle of [constant RADIUS] next to [constant NEAR] that lies all on water.
static func middle() -> Vector2:
	for k: int in 8:
		var c := NEAR + Vector2.from_angle(TAU * k / 8.0) * RADIUS
		var ok := true
		for i: int in 16:
			var p := c + Vector2.from_angle(TAU * i / 16.0) * (RADIUS + 1.5)
			ok = ok and WaterQuery.at(Vector3(p.x, 0, p.y)).wet()
		if ok:
			return c
	return Vector2.INF


static func run(t: SceneTree) -> void:
	var c := middle()
	t.call("check", "kreis: Platz auf dem Wasser", c != Vector2.INF, "%s" % NEAR)
	if c == Vector2.INF:
		return
	var car := Node3D.new()
	car.set_meta(WaveSources.SIZE_META, WaveSources.CAR_SIZE)
	t.root.add_child(car)
	var f: Node = t.call("field")
	var lv := WaterQuery.at(Vector3(c.x, 0, c.y)).level
	# One field step per frame on a slow machine: move by a step, not by a 60 Hz frame.
	var ang := 0.0
	for i: int in int(SECS / WaveField.STEP):
		ang += SPEED / RADIUS * WaveField.STEP
		var p := c + Vector2.from_angle(ang) * RADIUS
		var v := Vector2.from_angle(ang + PI / 2) * SPEED
		car.position = Vector3(p.x, lv, p.y)
		WaterQuery.bodies.report(car, car.position, Vector3(v.x, 0, v.y), 0.5, lv)
		f.set("focus_override", c)
		await PART.look(t, Vector3(c.x + 9, lv + 8, c.y + 9), Vector3(c.x, lv, c.y))
	await t.call("shot", "auto_kreis", true)
	f.set("focus_override", null)
	car.queue_free()
