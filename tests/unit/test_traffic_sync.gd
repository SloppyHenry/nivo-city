extends "res://tests/test_case.gd"
## Tests for the traffic sync: TrafficCodec, `verkehr` message, TrafficMirror gliding.


func test_codec_round_trip() -> void:
	var cars: Array = [[7, Vector3(123.45, 1.2, -400.0), PI / 2.0]]
	var people: Array = [[300, Vector2(-12.5, 88.0), PI, TrafficCodec.MOVING]]
	var data := TrafficCodec.pack(cars, people)
	assert_eq(data.size(), 1 + 2 + TrafficCodec.CAR_BYTES + 2 + TrafficCodec.PERSON_BYTES)
	var back := TrafficCodec.unpack(data)
	var car: Vector4 = back["autos"][7]
	assert_almost_eq(car.x, 123.45, 0.051)
	assert_almost_eq(car.y, 1.2, 0.011)
	assert_almost_eq(car.z, -400.0, 0.051)
	assert_almost_eq(car.w, PI / 2.0, TAU / 256.0)
	var person: Vector4 = back["leute"][300]
	assert_almost_eq(person.x, -12.5, 0.051)
	assert_almost_eq(person.y, 88.0, 0.051)
	assert_eq(int(person.w), TrafficCodec.MOVING)


## Far out on a big map (over 1 km) nothing is cut off; heights keep 2 cm.
func test_codec_reaches_beyond_one_kilometre() -> void:
	var cars: Array = [[3, Vector3(1826.3, 41.27, -1194.9), 0.0]]
	var people: Array = [[9, Vector2(-2500.0, 3000.0), 0.0, 0]]
	var back := TrafficCodec.unpack(TrafficCodec.pack(cars, people))
	var car: Vector4 = back["autos"][3]
	assert_almost_eq(car.x, 1826.3, 0.051)
	assert_almost_eq(car.z, -1194.9, 0.051)
	assert_almost_eq(car.y, 41.27, 0.011)
	var person: Vector4 = back["leute"][9]
	assert_almost_eq(person.x, -2500.0, 0.051)
	assert_almost_eq(person.y, 3000.0, 0.051)
	assert_eq(TrafficCodec.VERSION, 2)


func test_codec_rejects_broken_data() -> void:
	assert_true(TrafficCodec.unpack(PackedByteArray([9, 0, 0, 0, 0])).is_empty())
	var data := TrafficCodec.pack([[1, Vector3.ZERO, 0.0]], [])
	assert_true(TrafficCodec.unpack(data.slice(0, data.size() - 3)).is_empty())


## Estimate from the traffic sync doc: 150 cars and 60 people fit well under the limit.
func test_full_message_size() -> void:
	var cars: Array = []
	for i: int in 150:
		cars.append([i, Vector3(i, 0.0, -i), 0.0])
	var people: Array = []
	for i: int in 60:
		people.append([i, Vector2(i, i), 0.0, 0])
	var text := TrafficCodec.to_text(TrafficCodec.pack(cars, people))
	var msg := GameMessage.traffic("gast", text)
	var wire := GameMessage.encode(msg)
	assert_false(wire.is_empty())
	assert_true(wire.length() < 3000, "Länge %d" % wire.length())
	assert_eq(GameMessage.decode(wire)["daten"], text)


func test_mirror_glides_between_states() -> void:
	var mirror := TrafficMirror.new()
	mirror.receive(TrafficCodec.to_text(TrafficCodec.pack([], [[0, Vector2.ZERO, 0.0, 0]])))
	assert_true(mirror.active)
	mirror._now = 0.5
	mirror.receive(TrafficCodec.to_text(TrafficCodec.pack([], [[0, Vector2(10, 0), 0.0, 0]])))
	var e: Dictionary = mirror._people[0]
	assert_almost_eq(float(e["span"]), 0.5, 0.001)
	e["age"] = 0.25
	assert_almost_eq(TrafficMirror._shown(e).x, 5.0, 0.05)
	mirror.free()


func test_car_gaps_rust_matches_gdscript() -> void:
	var pos := PackedVector2Array([Vector2(0, 0), Vector2(0, 10), Vector2(0.5, 30), Vector2(5, 3)])
	var up := Vector2(0, 1)
	var head := PackedVector2Array([up, up, up, Vector2(1, 0)])
	var extra := PackedVector2Array([Vector2(0, 16)])
	CarGaps.enabled = false
	var slow := CarGaps.all(pos, head, extra)
	CarGaps.enabled = true
	var fast := CarGaps.all(pos, head, extra)
	assert_almost_eq(slow[0], 10.0 - VehicleDriver.CAR_LENGTH, 0.001)
	assert_almost_eq(slow[1], 6.0 - VehicleDriver.CAR_LENGTH, 0.001, "Hindernis vor dem Vordermann")
	for i: int in pos.size():
		if is_inf(slow[i]):
			assert_true(is_inf(fast[i]), "Auto %d" % i)
		else:
			assert_almost_eq(fast[i], slow[i], 0.001, "Auto %d" % i)
