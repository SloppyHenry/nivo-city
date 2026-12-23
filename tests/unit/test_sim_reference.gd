extends "res://tests/test_case.gd"
## The city simulation recomputes the recorded reference run ([TestSimTrace]):
## basis for the port to Rust (same behaviour before and after the rebuild).

## Permitted deviation of distance and speed (rounding, f32 in Rust).
const TOL := 0.05


func test_simulation_matches_reference() -> void:
	var text := FileAccess.get_file_as_string(TestSimTrace.path())
	assert_true(not text.is_empty(), "Referenz fehlt: tools/dev/messung/sim_reference.gd")
	var want: Array = JSON.parse_string(text)
	var root := (Engine.get_main_loop() as SceneTree).root
	var got := TestSimTrace.record(root)
	assert_eq(TestSimTrace.used_native, LaneSim.active(), "Rust-Verkehr, sofern gebaut")
	assert_eq(got.size(), want.size(), "Stichproben")
	for i: int in mini(got.size(), want.size()):
		var g: Dictionary = got[i]
		var w: Dictionary = want[i]
		assert_eq(g["ampeln"], _ints(w["ampeln"]), "Ampeln bei Stichprobe %d" % i)
		var bad := _car_mismatch(g["autos"], w["autos"])
		assert_eq(bad, "", "Autos bei Stichprobe %d" % i)
		assert_eq(_people_mismatch(g["leute"], w["leute"]), "", "Leute bei Stichprobe %d" % i)


static func _ints(a: Array) -> Array:
	var out: Array = []
	for v: Variant in a:
		out.append(int(v))
	return out


## First person deviating by more than [constant TOL] m, as text; "" if everything matches.
static func _people_mismatch(got: Array, want: Array) -> String:
	if got.size() != want.size():
		return "Anzahl %d statt %d" % [got.size(), want.size()]
	for k: int in got.size():
		var g: Array = got[k]
		var w: Array = want[k]
		if absf(float(g[0]) - float(w[0])) > TOL or absf(float(g[1]) - float(w[1])) > TOL:
			return "Person %d: %s statt %s" % [k, g, w]
	return ""


## First deviation as text, "" if everything matches.
static func _car_mismatch(got: Array, want: Array) -> String:
	if got.size() != want.size():
		return "Anzahl %d statt %d" % [got.size(), want.size()]
	for k: int in got.size():
		var g: Array = got[k]
		var w: Array = want[k]
		if int(g[0]) != int(w[0]):
			return "Auto %d: Stück %d statt %d" % [k, g[0], w[0]]
		if absf(float(g[1]) - float(w[1])) > TOL or absf(float(g[2]) - float(w[2])) > TOL:
			return "Auto %d: s/v %s statt %s" % [k, g, w]
	return ""


## Rust poses the cars on the road surface like [CarPose] (height, pitch, roll).
func test_native_pose_matches_car_pose() -> void:
	if not LaneSim.active():
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	var root := (Engine.get_main_loop() as SceneTree).root
	var time := [0.0]
	var city := TestSimTrace.build_city(root, time)
	var traffic := city.life.vehicles
	for _k: int in 30:
		city.life.controller.tick(0.1)
		traffic.step(0.1)
	var n := traffic.native_stride
	var st := traffic.native_state
	var worst := 0.0
	var posed := 0
	for i: int in traffic.vehicles.size():
		if is_nan(st[i * n + 10]):
			continue
		posed += 1
		if StationCars.is_bay_car(traffic.vehicles[i]):
			continue  # stands on the floor of its hall, not on the road
		var lane := st[i * n + 1]
		var at := Vector2(st[i * n], st[i * n + 2])
		var pose := CarPose.solve(
			traffic.road, at, st[i * n + 9], lane, lane + StreetMesher.Y_OFFSET
		)
		for k: int in 3:
			worst = maxf(worst, absf(pose[k] - st[i * n + 10 + k]))
	assert_eq(posed, traffic.vehicles.size(), "alle Autos von Rust aufgestellt")
	assert_true(worst < 1e-3, "Abweichung %f" % worst)
	MapSource.reset()
	city.free()
