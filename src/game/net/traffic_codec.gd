class_name TrafficCodec
extends RefCounted
## Binärformat der Nachricht `verkehr` (docs/server/VERKEHR_SYNC.md): Autos und Leute mit
## Kennnummer, Lage im 2-cm-Raster und Blick in 256 Stufen.

const VERSION := 1
## Rasterweite der Lage in m; i16 reicht damit bis ±655 m.
const STEP := 0.02
const CAR_BYTES := 9
const PERSON_BYTES := 8
## Flags je Person.
const MOVING := 1
const CROSSING := 2


## Packt [param cars] (je [id, Vector3 lage, blick]) und [param people]
## (je [id, Vector2 lage, blick, flags]).
static func pack(cars: Array, people: Array) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	buf.put_u8(VERSION)
	buf.put_u16(cars.size())
	for c: Array in cars:
		var p: Vector3 = c[1]
		buf.put_u16(int(c[0]))
		buf.put_16(_q(p.x))
		buf.put_16(_q(p.z))
		buf.put_16(_q(p.y))
		buf.put_u8(_yaw(float(c[2])))
	buf.put_u16(people.size())
	for e: Array in people:
		var q: Vector2 = e[1]
		buf.put_u16(int(e[0]))
		buf.put_16(_q(q.x))
		buf.put_16(_q(q.y))
		buf.put_u8(_yaw(float(e[2])))
		buf.put_u8(int(e[3]))
	return buf.data_array


## Gegenstück zu [method pack]: {"autos": {id: Vector4(x, y, z, blick)},
## "leute": {id: Vector4(x, z, blick, flags)}}; {} bei kaputten Daten.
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
		var x := _f(buf.get_16())
		var z := _f(buf.get_16())
		cars[id] = Vector4(x, _f(buf.get_16()), z, _unyaw(buf.get_u8()))
	var people := {}
	var m := buf.get_u16()
	if buf.get_available_bytes() < m * PERSON_BYTES:
		return {}
	for _i: int in m:
		var id := buf.get_u16()
		var x := _f(buf.get_16())
		var z := _f(buf.get_16())
		var yaw := _unyaw(buf.get_u8())
		people[id] = Vector4(x, z, yaw, buf.get_u8())
	return {"autos": cars, "leute": people}


static func to_text(data: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(data)


static func from_text(text: String) -> PackedByteArray:
	return Marshalls.base64_to_raw(text)


static func _q(v: float) -> int:
	return clampi(roundi(v / STEP), -32768, 32767)


static func _f(v: int) -> float:
	return v * STEP


static func _yaw(yaw: float) -> int:
	return posmod(roundi(yaw / TAU * 256.0), 256)


static func _unyaw(v: int) -> float:
	return v / 256.0 * TAU
