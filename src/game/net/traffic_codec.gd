class_name TrafficCodec
extends RefCounted
## Binary format of the `verkehr` message (docs/multiplayer/TRAFFIC_SYNC.md): cars and people with
## ID, ground position on a 10 cm grid, height on a 2 cm grid and heading in 256 steps.

## 2: ground grid 10 cm (was 2 cm, which cut maps off at ±655 m).
const VERSION := 2
## Grid size of the height in m (i16: ±655 m).
const STEP := 0.02
## Grid size of x and z in m; i16 then reaches ±3276 m (a 3 km map off centre).
const STEP_XZ := 0.1
const CAR_BYTES := 9
const PERSON_BYTES := 8
## Flags je Person.
const MOVING := 1
const CROSSING := 2
const GREET := 4
const STUMBLE := 8
const BARK := 16
## Pose at a place (two bits): 32 inside, 64 seated, 96 bent down.
const POSE_MASK := 96
const INSIDE := 32
const SIT := 64
const BEND := 96
## With this bit the pose bits mean a gesture standing: 0 talking, 32 eating.
const GESTURE := 128
const TALK := 128
const EAT := 160
## Knocked out by a car, lying on the ground.
const KNOCKED_OUT := 192
## Standing aside looking at a shop window, a poster or the phone.
const LOOK := 224


## Packs [param cars] (each [id, Vector3 position, heading]) and [param people]
## (each [id, Vector2 position, heading, flags]).
static func pack(cars: Array, people: Array) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.put_u8(VERSION)
	buf.put_u16(cars.size())
	for c: Array in cars:
		var p: Vector3 = c[1]
		buf.put_u16(int(c[0]))
		buf.put_16(_q(p.x, STEP_XZ))
		buf.put_16(_q(p.z, STEP_XZ))
		buf.put_16(_q(p.y))
		buf.put_u8(_yaw(float(c[2])))
	buf.put_u16(people.size())
	for e: Array in people:
		var q: Vector2 = e[1]
		buf.put_u16(int(e[0]))
		buf.put_16(_q(q.x, STEP_XZ))
		buf.put_16(_q(q.y, STEP_XZ))
		buf.put_u8(_yaw(float(e[2])))
		buf.put_u8(int(e[3]))
	return buf.data_array


## Counterpart of [method pack]: {"autos": {id: Vector4(x, y, z, heading)},
## "leute": {id: Vector4(x, z, heading, flags)}}; {} on broken data.
static func unpack(data: PackedByteArray) -> Dictionary:
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	if data.size() < 5 or buf.get_u8() != VERSION:
		return {}
	var cars := {}
	var n := buf.get_u16()
	if buf.get_available_bytes() < n * CAR_BYTES + 2:
		return {}
	for _i: int in n:
		var id := buf.get_u16()
		var x := _f(buf.get_16(), STEP_XZ)
		var z := _f(buf.get_16(), STEP_XZ)
		cars[id] = Vector4(x, _f(buf.get_16()), z, _unyaw(buf.get_u8()))
	var people := {}
	var m := buf.get_u16()
	if buf.get_available_bytes() < m * PERSON_BYTES:
		return {}
	for _i: int in m:
		var id := buf.get_u16()
		var x := _f(buf.get_16(), STEP_XZ)
		var z := _f(buf.get_16(), STEP_XZ)
		var yaw := _unyaw(buf.get_u8())
		people[id] = Vector4(x, z, yaw, buf.get_u8())
	return {"autos": cars, "leute": people}


static func to_text(data: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(data)


static func from_text(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text)


static func _q(v: float, step := STEP) -> int:
	return clampi(roundi(v / step), -32768, 32767)


static func _f(v: int, step := STEP) -> float:
	return v * step


static func _yaw(yaw: float) -> int:
	return posmod(roundi(yaw / TAU * 256.0), 256)


static func _unyaw(v: int) -> float:
	return v / 256.0 * TAU
