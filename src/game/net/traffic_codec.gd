class_name TrafficCodec
extends RefCounted
## Binary format of the `verkehr` message (docs/multiplayer/TRAFFIC_SYNC.md): cars and people with
## ID, ground position on a 10 cm grid, height on a 2 cm grid and heading in 256 steps.

## 2: ground grid 10 cm (was 2 cm, which cut maps off at ±655 m).
## 3: one more byte per car (horn, hazard lights, blue light) and per person (reaction).
const VERSION := 3
## Older stand still read (the extra bytes then count as 0).
const OLD_VERSION := 2
## Grid size of the height in m (i16: ±655 m).
const STEP := 0.02
## Grid size of x and z in m; i16 then reaches ±3276 m (a 3 km map off centre).
const STEP_XZ := 0.1
const CAR_BYTES := 10
const PERSON_BYTES := 9
const DOG_BYTES := 6
## Flags per car (version 3): horn, hazard lights, blue light with siren, police, ambulance.
const HONK := 1
const HAZARD := 2
const SIREN := 4
const POLICE := 8
const AMBULANCE := 16
## Indicators and brake light.
const LEFT := 32
const RIGHT := 64
const BRAKE := 128
## The person's second byte sits above the first in the flags (bits 8 to 15): reaction code in
## the low five bits ([CitizenReact]), head turn in eighths of a turn in the top three.
const ACT_SHIFT := 8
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


## Packs [param cars] (each [id, Vector3 position, heading] and optionally flags) and
## [param people] (each [id, Vector2 position, heading, flags with the act byte above]).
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
		buf.put_u8(int(c[3]) if c.size() > 3 else 0)
	buf.put_u16(people.size())
	for e: Array in people:
		var q: Vector2 = e[1]
		buf.put_u16(int(e[0]))
		buf.put_16(_q(q.x, STEP_XZ))
		buf.put_16(_q(q.y, STEP_XZ))
		buf.put_u8(_yaw(float(e[2])))
		buf.put_u8(int(e[3]) & 255)
		buf.put_u8((int(e[3]) >> ACT_SHIFT) & 255)
	return buf.data_array


## Loose dogs behind the people (optional last section, Rust `pack_dogs`): {id: Vector2}.
static func _dogs(buf: StreamPeerBuffer) -> Dictionary:
	var out := {}
	var n := buf.get_u8() if buf.get_available_bytes() > 0 else 0
	if buf.get_available_bytes() < n * DOG_BYTES:
		return out
	for _i: int in n:
		var id := buf.get_u16()
		var x := _f(buf.get_16(), STEP_XZ)
		out[id] = Vector2(x, _f(buf.get_16(), STEP_XZ))
	return out


## Cars missing from the traffic because players have them (optional section behind the dogs,
## Rust `pack_taken`).
static func _taken(buf: StreamPeerBuffer) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := buf.get_u16() if buf.get_available_bytes() >= 2 else 0
	if buf.get_available_bytes() < n * 2:
		return out
	for _i: int in n:
		out.append(buf.get_u16())
	return out


## Street heights under the people [param ids] (optional last section, Rust `pack_heights`, in
## the order of the people): {id: m}; empty on flat ground and from older servers.
static func _heights(buf: StreamPeerBuffer, ids: Array) -> Dictionary:
	var out := {}
	var n := buf.get_u16() if buf.get_available_bytes() >= 2 else 0
	if n != ids.size() or buf.get_available_bytes() < n * 2:
		return out
	for id: int in ids:
		out[id] = _f(buf.get_16())
	return out


## Counterpart of [method pack]: {"autos": {id: Vector4(x, y, z, heading)},
## "leute": {id: Vector4(x, z, heading, flags)}, "autoflags": {id: flags},
## "hunde": {id: Vector2}, "weg": [ids], "hoehen": {id: m}}; {} on broken data
## or an unknown version. Version 2 (one byte less each) is read with the extra bytes 0.
static func unpack(data: PackedByteArray) -> Dictionary:
	var buf := StreamPeerBuffer.new()
	buf.data_array = data
	var version := buf.get_u8() if data.size() >= 5 else -1
	if version != VERSION and version != OLD_VERSION:
		return {}
	var extra := 1 if version == VERSION else 0
	var cars := {}
	var car_flags := {}
	var n := buf.get_u16()
	if buf.get_available_bytes() < n * (CAR_BYTES - 1 + extra) + 2:
		return {}
	for _i: int in n:
		var id := buf.get_u16()
		var x := _f(buf.get_16(), STEP_XZ)
		var z := _f(buf.get_16(), STEP_XZ)
		cars[id] = Vector4(x, _f(buf.get_16()), z, _unyaw(buf.get_u8()))
		car_flags[id] = buf.get_u8() if extra == 1 else 0
	var people := {}
	var m := buf.get_u16()
	if buf.get_available_bytes() < m * (PERSON_BYTES - 1 + extra):
		return {}
	for _i: int in m:
		var id := buf.get_u16()
		var x := _f(buf.get_16(), STEP_XZ)
		var z := _f(buf.get_16(), STEP_XZ)
		var yaw := _unyaw(buf.get_u8())
		var flags := buf.get_u8()
		if extra == 1:
			flags |= buf.get_u8() << ACT_SHIFT
		people[id] = Vector4(x, z, yaw, flags)
	var out := {"autos": cars, "leute": people, "autoflags": car_flags, "hunde": _dogs(buf)}
	out["weg"] = _taken(buf)
	out["hoehen"] = _heights(buf, people.keys())
	return out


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
