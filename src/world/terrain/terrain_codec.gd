class_name TerrainCodec
extends RefCounted
## Höhengitter <-> Kartenwörterbuch `gelaende` (Kartenformat v2). Höhen als float32 (Bytes),
## Wasser und Boden als Bytes; alles Deflate-gepackt und base64 (nur Daten, kein Code).

const MAX_CELLS := 1000000
const MIN_CELL := 2.0
const MAX_CELL := 64.0


## Wörterbuch für `karte.json`; leer, solange das Gelände flach und ungemalt ist.
static func encode(f: HeightField) -> Dictionary:
	if f == null or f.is_flat():
		return {}
	return {
		"ursprung": [f.origin.x, f.origin.y],
		"zelle": f.cell,
		"breite": f.cols,
		"tiefe": f.rows,
		"hoehe": _pack(f.heights.to_byte_array()),
		"wasser": _pack(f.water),
		"boden": _pack(f.soil),
	}


## Gitter aus [d]; null bei kaputten Daten (die Karte wird dann flach gelesen).
static func decode(d: Dictionary) -> HeightField:
	var cols := int(d.get("breite", 0))
	var rows := int(d.get("tiefe", 0))
	var cell := float(d.get("zelle", 0.0))
	var o: Variant = d.get("ursprung")
	if (
		cols < 2
		or rows < 2
		or cols * rows > MAX_CELLS
		or not o is Array
		or (o as Array).size() != 2
	):
		return null
	if cell < MIN_CELL or cell > MAX_CELL:
		return null
	var n := cols * rows
	var hb := _unpack(d.get("hoehe"), n * 4)
	var wb := _unpack(d.get("wasser"), n)
	var sb := _unpack(d.get("boden"), n)
	if hb.is_empty() or wb.is_empty() or sb.is_empty():
		return null
	var f := HeightField.create(Rect2(float(o[0]), float(o[1]), cols * cell, rows * cell), cell)
	f.water = wb
	f.soil = sb
	f.heights = hb.to_float32_array()
	return f


static func _pack(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))


static func _unpack(v: Variant, size: int) -> PackedByteArray:
	if not v is String or (v as String).length() > 8 * 1024 * 1024:
		return PackedByteArray()
	var rx := RegEx.create_from_string("^[A-Za-z0-9+/]*={0,2}$")
	if rx.search(v as String) == null:
		return PackedByteArray()
	var raw := Marshalls.base64_to_raw(v as String)
	if raw.is_empty():
		return PackedByteArray()
	var out := raw.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	return out if out.size() == size else PackedByteArray()
