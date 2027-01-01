extends "res://tests/test_case.gd"
## Falling into the water: a figure off a quay ([FigureFall]), a car over the edge ([CarPlunge],
## [CarWater]) and both at the other players ([RemotePlunge], [CarAfloat], [SwimRules]). Quay at
## 4 m, river 120 m wide, level -0.2, shallow at the foot of the quay.

const DT := 1.0 / 60.0
const QUAY := 4.0
## The quay reaches out to this z: over deep water, or only to its shallow foot (60).
const PIER := 46.0
const P := AvatarSwim.Posture

var _edge := PIER


func before_each() -> void:
	_edge = PIER
	WaterQuery.use_city(
		{"rivers": [{"width": 120, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)


func after_each() -> void:
	WaterQuery.reset()


func _ground(x: float, z: float, _near: float) -> float:
	var w := WaterQuery.at(Vector2(x, z))
	return w.bed if z < _edge and w.wet() else QUAY


func _figure(z: float) -> AvatarController:
	var a := AvatarController.new()
	a.ground = _ground
	a.swim.ground = _ground
	a.place(Vector2(0, z), PI)
	a.position.y = QUAY
	return a


## Runs towards the water for [param secs]; the postures shown, in order.
func _run(a: AvatarController, secs: float, jump_at := -1.0) -> Array[int]:
	var seen: Array[int] = []
	for i: int in int(secs / DT):
		if jump_at >= 0.0 and a.position.z < jump_at and a.swim.posture == P.DRY:
			a.try_jump()
		a.last_position = a.position
		a.step(DT, Vector2(0, -1), true)
		a._air(DT)
		if a.swim.fall.began:
			a.swim.fall.began = false
			a.jump.stop()
		if seen.is_empty() or seen.back() != a.swim.posture:
			seen.append(a.swim.posture)
	return seen


func test_figure_falls_goes_under_and_comes_up() -> void:
	var a := _figure(PIER + 1.0)
	var fell := 0
	var low := INF
	for i: int in int(6.0 / DT):
		_run(a, DT * 1.5)
		fell += int(a.swim.posture == P.FALL)
		low = minf(low, a.position.y)
	assert_true(fell * DT > 0.6 and fell * DT < 1.2, "sichtbar gefallen: %.2f s" % (fell * DT))
	assert_true(low < -1.6, "eingetaucht: %.2f" % low)
	assert_eq(a.swim.posture, P.SWIM, "wieder oben")
	a.free()


func test_stepping_off_a_quay_lands_on_the_feet_in_the_shallows() -> void:
	_edge = 60.0
	var a := _figure(60.2)
	var seen: Array[int] = []
	for i: int in int(2.0 / DT):
		a.step(DT, Vector2(0, -0.3) if a.position.z > 59.9 else Vector2.ZERO, false)
		if seen.is_empty() or seen.back() != a.swim.posture:
			seen.append(a.swim.posture)
	assert_eq(seen, [P.DRY, P.FALL, P.WADE] as Array[int], "fällt, steht im Flachen")
	a.free()


func test_jump_with_a_run_up_is_a_header() -> void:
	var a := _figure(PIER + 3.0)
	var seen := _run(a, 7.0, PIER + 0.4)
	assert_true(seen.has(P.HEADER), "Kopfsprung: %s" % [seen])
	assert_false(seen.has(P.FALL), "nicht Füße voraus")
	assert_eq(seen.back(), P.SWIM)
	a.free()


func test_out_of_the_sunken_car_the_figure_comes_up() -> void:
	var a := AvatarController.new()
	a.ground = _ground
	a.place(Vector2(0, 0), 0.0, -3.0)
	assert_eq(a.swim.posture, P.DIVE)
	assert_almost_eq(a.position.y, -3.0, 0.01)
	for i: int in int(5.0 / DT):
		a.step(DT, Vector2.ZERO, false)
	assert_eq(a.swim.posture, P.SWIM)
	a.free()


func test_server_takes_falling_figures() -> void:
	var p := PlayerRecord.new("gast")
	var msg := {"x": 0.0, "z": 0.0, "yaw": 0.0, "modus": 1, "haltung": P.HEADER, "hoehe": 2.5}
	SwimRules.move(p, msg, Vector2(0, 0), 1, 1.0)
	assert_eq(p.posture, P.HEADER)
	assert_eq(SwimRules.entry_fields(p), {"haltung": P.HEADER, "hoehe": 2.5})


func _car_fall(from: Vector3, vel: Vector3) -> CarPlunge:
	var size := CarPlunge.size_of(null, VehicleModels.model(VehicleModels.PLAYER_TYPE))
	return CarPlunge.begin(null, size, from, Vector3(PI, 0.0, 0.0), vel)


func test_car_tips_hits_floats_and_sinks_nose_first() -> void:
	var p := _car_fall(Vector3(0, QUAY, 8), Vector3(0, 0, -12))
	var hit := 0.0
	var steepest := 0.0
	var sank := 0.0
	for i: int in int(60.0 / DT):
		p.step(DT)
		hit = maxf(hit, p.hit)
		if p.wet_time > 3.0 and p.roof_under < 0.3:
			steepest = maxf(steepest, p.turn.y)
		if p.roof_under > 0.3 and p.wet_time > 2.0 and sank == 0.0:
			sank = p.wet_time
		if p.rests():
			break
	assert_true(hit > 6.0, "Aufprall %.1f m/s" % hit)
	assert_true(sank > 3.0, "treibt %.1f s" % sank)
	assert_true(steepest > 0.05, "Motorseite zuerst: %.2f" % steepest)
	assert_true(p.rests(), "liegt auf dem Grund")
	assert_false(p.lit, "Licht aus")


func test_left_car_of_another_player_drifts_on_once() -> void:
	var root := Node3D.new()
	var left := Node3D.new()
	root.add_child(left)
	var p := _car_fall(Vector3(0, 0, 0), Vector3.ZERO)
	for i: int in 30:
		p.step(DT)
	CarAfloat.leave(left, p, "gast")
	assert_eq(CarAfloat.claim("gast", Vector2(300, 0)), null, "zu weit weg")
	assert_eq(CarAfloat.claim("gast", Vector2(0, 0)), p, "derselbe Sturz geht weiter")
	assert_eq(CarAfloat.claim("gast", Vector2(0, 0)), null, "nur einmal")
	var parked := Node3D.new()
	root.add_child(parked)
	var size := CarPlunge.size_of(null, null)
	CarAfloat.park(parked, CarPlunge.sunk(null, size, Vector3(0, -4, 0), 0.0), "gast")
	var again := Node3D.new()
	root.add_child(again)
	CarAfloat.leave(again, p, "gast")
	assert_eq((parked.get_node("Treibt") as CarAfloat).plunge, p, "das geparkte treibt weiter")
	assert_true(again.is_queued_for_deletion(), "kein zweites Auto")
	root.free()


func test_impact_fountain_only_for_hard_hits() -> void:
	var w := WaterImpact.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(w)
	var body := Node3D.new()
	if w._pool.is_empty():
		w._ready()
	w._on_entered(body, Vector3.ZERO, Vector3(0, -2, 0))
	assert_eq(w._next, 0, "kleiner Platscher")
	w._on_entered(body, Vector3.ZERO, Vector3(0, -9, 0))
	assert_eq(w._next, 1 % w._pool.size(), "Fontäne")
	assert_true(w._pool[0].column.emitting)
	assert_true(w._big.column.amount > 3 * w._pool[0].column.amount, "Auto wirft mehr Wasser")
	body.set_meta(WaveSources.CAR_META, true)
	w._on_entered(body, Vector3.ZERO, Vector3(0, -6, 4))
	assert_true(w._big.column.emitting, "große Fontäne")
	assert_eq(w._next, 1 % w._pool.size(), "nicht die der Figur")
	body.free()
	w.free()
