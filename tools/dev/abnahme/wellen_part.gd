extends RefCounted
## Scenes of wellen_test.gd: pictures in the Neontal and on the editor test map, GPU time.

const KREIS := preload("res://tools/dev/abnahme/wellen_kreis.gd")
const SWIM: GDScript = preload("res://tools/dev/abnahme/schwimmen_part.gd")
const WEATHER := "res://src/world/environment/weather_view.gd"
const SHOTS := "res://.tmp/shots/wellen/%s.png"


static func modes(t: SceneTree) -> Node:
	return t.root.find_child("PlayerModeSwitch", true, false)


static func look(t: Object, eye: Vector3, at: Vector3, n := 1) -> void:
	var c: Camera3D = t.call("cam")
	c.make_current()
	for i: int in n:
		c.look_at_from_position(eye, at, Vector3.UP)
		await t.call("frames", 1)


## Follows [param a] with the test camera from [param off] for [param secs].
static func follow(t: Object, a: Node3D, off: Vector3, secs: float) -> void:
	for i: int in int(secs * 60.0):
		await look(t, a.global_position + off, a.global_position)


## Camera 5 m behind (south of) and 2 m above [param a], looking flat to the north.
static func flat(t: Object, a: Node3D, secs: float) -> void:
	for i: int in int(secs * 60.0):
		var p := a.global_position
		await look(t, p + Vector3(0.6, 2.0, -5.0), p + Vector3(0, 0.4, 25.0))


## Picture of a swimmer; red if the figure does not swim or is too near the bank.
static func swim_shot(t: Object, a: Node3D, name: String) -> void:
	var ok: bool = SWIM.posture(a) == 2 and a.global_position.z < -478.0
	t.call(
		"check", "%s: schwimmt im Fluss" % name, ok, SWIM.line(a) + " z=%.1f" % a.global_position.z
	)
	await t.call("shot", name, true)


static func neontal(t: SceneTree) -> void:
	var m := modes(t)
	# First, while play mode still starts in the car.
	await car_in(t, m)
	m.call("put", Vector2(-20, -466), PI, 1)
	await t.call("frames", 40)
	var a: Node3D = m.get("avatar")
	var waded: bool = await SWIM.walk(
		t,
		a,
		false,
		15.0,
		func(n: Node3D) -> bool:
			return SWIM.posture(n) == 1 and n.get("swim").get("water").get("depth") > 0.45
	)
	t.call("check", "neontal: waten", waded, SWIM.line(a))
	SWIM.press("vor", true, false)
	await follow(t, a, Vector3(3.5, 1.8, 2.5), 0.8)
	await t.call("shot", "waten", true)
	var swam: bool = await SWIM.walk(
		t, a, false, 15.0, func(n: Node3D) -> bool: return SWIM.posture(n) == 2
	)
	t.call("check", "neontal: schwimmt", swam, SWIM.line(a))
	# On out to at least 10 m from the bank, then turn towards the lit city on the north bank:
	# seen from 5 m behind and 2 m above, flat, the wake lies in the mirrored lights.
	SWIM.press("vor", true, false)
	await follow(t, a, Vector3(1.0, 2.5, 5.0), 9.0)
	a.call("place", Vector2(a.position.x, a.position.z), 0.0)
	a.get("camera").call("reset_behind", 0.0)
	await flat(t, a, 2.5)
	await swim_shot(t, a, "schwimmer_kielwasser")
	SWIM.press("vor", false, false)
	await flat(t, a, 2.5)
	await swim_shot(t, a, "schwimmer_steht")
	await follow(t, a, Vector3(0.5, 8.0, -3.0), 0.3)
	await swim_shot(t, a, "schwimmer_oben")
	await rain(t)


static func car_in(t: SceneTree, m: Node) -> void:
	m.call("put", Vector2(40, -466), PI, 2)
	await t.call("frames", 60)
	var car: Node3D = m.get("_drive").get("car")
	if car == null:
		t.call("check", "auto: da", false, "")
		return
	var hit := [false]
	var on_in := func(body: Object, _p: Vector3, _v: Vector3) -> void:
		if body == car:
			hit[0] = true
	WaterQuery.bodies.entered.connect(on_in)
	Input.action_press("car_forward")
	for i: int in 360:
		await look(
			t,
			car.global_position + Vector3(1.0, 2.0, -7.0),
			car.global_position + Vector3(0, 0.5, 20)
		)
		if hit[0]:
			break
	t.call("check", "auto: meldet sich im Wasser", hit[0], "%s" % car.global_position)
	await look(
		t,
		car.global_position + Vector3(1.0, 2.0, -7.0),
		car.global_position + Vector3(0, 0.5, 20),
		18
	)
	await t.call("shot", "auto_hinein", true)
	await look(
		t,
		car.global_position + Vector3(1.0, 2.0, -7.0),
		car.global_position + Vector3(0, 0.5, 20),
		60
	)
	Input.action_release("car_forward")
	await t.call("shot", "auto_treibt")
	WaterQuery.bodies.entered.disconnect(on_in)


static func rain(t: SceneTree) -> void:
	var wv: GDScript = load(WEATHER)
	wv.set("forced", "regen")
	await look(t, Vector3(-30, 1.7, -470), Vector3(20, 0, -540), 600)
	t.call("check", "regen: regnet", float(wv.get("rain_now")) > 0.3, "%s" % wv.get("rain_now"))
	await t.call("shot", "regen_fluss", true)
	# Flat over the river towards the city lights on the north bank.
	await look(t, Vector3(-20, 0.7, -492), Vector3(-15, 1.5, -440), 30)
	await t.call("shot", "regen_nah", true)
	wv.set("forced", "klar")


## Editor map: jump into the harbour basin (5 pictures 0.2 s apart), the shore wall, a fall.
static func editor(t: SceneTree) -> void:
	var m := modes(t)
	m.call("put", Vector2(212, 26), PI, 1)
	await t.call("frames", 40)
	var a: Node3D = m.get("avatar")
	var hit := [Vector3.INF]
	var on_in := func(body: Object, p: Vector3, _v: Vector3) -> void:
		if body == a and hit[0] == Vector3.INF:
			hit[0] = p
	WaterQuery.bodies.entered.connect(on_in)
	SWIM.press("vor", true, false)
	SWIM.press("schnell", true, false)
	for i: int in 300:
		await look(t, a.global_position + Vector3(5, 2.5, 3), a.global_position)
		if i % 20 == 10:
			SWIM.press("auf", true, false)
		elif i % 20 == 12:
			SWIM.press("auf", false, false)
		if hit[0] != Vector3.INF:
			break
	SWIM.press("vor", false, false)
	SWIM.press("schnell", false, false)
	WaterQuery.bodies.entered.disconnect(on_in)
	t.call("check", "becken: Sprung ins Wasser", hit[0] != Vector3.INF, SWIM.line(a))
	var p: Vector3 = hit[0] if hit[0] != Vector3.INF else a.global_position
	# 0.0 to 1.2 s after going in, 0.2 s apart.
	for k: int in 7:
		await look(t, p + Vector3(0.8, 2.0, -5.0), p + Vector3(0, 0.4, 20.0), 1 if k == 0 else 12)
		await t.call("shot", "sprung_%d" % k, k == 2 or k == 4 or k == 6)
	await swim_basin(t, a)
	await rain_basin(t, p)
	m.call("put", Vector2(212, 26), PI, 1)
	await t.call("frames", 40)
	await KREIS.run(t)
	await wall(t, m)
	await fall_foot(t)


static func wall(t: SceneTree, m: Node) -> void:
	m.call("put", Vector2(-232, -350), -PI / 2, 1)
	await t.call("frames", 40)
	var a: Node3D = m.get("avatar")
	var swam: bool = await SWIM.walk(
		t, a, false, 12.0, func(n: Node3D) -> bool: return SWIM.posture(n) == 2
	)
	t.call("check", "kaimauer: schwimmt", swam, SWIM.line(a))
	var w: Node = t.call("field")
	var at := a.global_position
	for i: int in 3:
		w.get("sources").call("burst", at + Vector3(-1.5, 0, i * 1.5), Vector3(0, -5, 0), 1.0)
	# Low over the river, looking at the wall: rings run against it and back.
	await look(t, at + Vector3(-7.0, 2.0, 1.5), at + Vector3(1.0, 0.0, 1.5), 50)
	await t.call("shot", "kaimauer_ringe", true)


## Rain rings in the basin where the jump went in, the camera low over the water.
## The swimmer's wake on deep water: 4 s on through the basin, seen from behind and above.
static func swim_basin(t: SceneTree, a: Node3D) -> void:
	SWIM.press("vor", true, false)
	for i: int in int(4.0 / WaveField.STEP):
		var q := a.global_position
		await look(t, q + Vector3(0.6, 2.2, -5.0), q + Vector3(0, 0, 6.0))
	t.call("check", "becken: schwimmt", SWIM.posture(a) == 2, SWIM.line(a))
	await t.call("shot", "becken_kielwasser", true)
	SWIM.press("vor", false, false)


static func rain_basin(t: SceneTree, p: Vector3) -> void:
	var wv: GDScript = load(WEATHER)
	wv.set("forced", "regen")
	await look(t, p + Vector3(0.8, 1.6, -5.0), p + Vector3(0, 0.0, 15.0), 600)
	t.call("check", "becken: regnet", float(wv.get("rain_now")) > 0.3, "%s" % wv.get("rain_now"))
	await t.call("shot", "becken_regen", true)
	wv.set("forced", "klar")


static func fall_foot(t: SceneTree) -> void:
	var falls: PackedVector4Array = WaveSources.falls
	t.call("check", "wasserfall: Fuß bekannt", falls.size() > 0, "%d" % falls.size())
	if falls.is_empty():
		return
	var f := falls[0]
	var foot := Vector3(f.x, f.w, f.y)
	await look(t, foot + Vector3(7, 4.5, 7), foot, 150)
	await t.call("shot", "wasserfall_fuss", true)


## [GPU ms of the 3D view, GPU ms of the field viewports, CPU ms of the field] over 120 frames;
## with [param on] a swimmer stand-in keeps the field busy at [param at].
static func gpu_ms(t: SceneTree, f: Node, on: bool, at: Vector3) -> Array:
	var rs := [t.call("sv").get_viewport_rid()]
	var own := []
	for v: Node in f.find_children("*", "SubViewport", false, false):
		own.append((v as SubViewport).get_viewport_rid())
	for r: RID in rs + own:
		RenderingServer.viewport_set_measure_render_time(r, true)
	var dummy := RefCounted.new()
	var sum := [0.0, 0.0, 0.0]
	for i: int in 120:
		if on:
			WaterQuery.bodies.report(dummy, at, Vector3(1.2, 0, 0.4), 0.9, at.y)
		await t.call("frames", 1)
		sum[0] += RenderingServer.viewport_get_measured_render_time_gpu(rs[0])
		for r: RID in own:
			sum[1] += RenderingServer.viewport_get_measured_render_time_gpu(r)
		sum[2] += float(f.get("cpu_us")) / 1000.0 if on else 0.0
	WaterQuery.bodies.clear()
	return [sum[0] / 120.0, sum[1] / 120.0, sum[2] / 120.0]
