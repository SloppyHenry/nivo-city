class_name TerrainCodec
extends RefCounted
## Height grid <-> map dictionary `gelaende` (map format v2). Heights as float32 (bytes),
## water and ground as bytes; all deflate-packed and base64 (data only, no code).
## Rivers and lakes as plain list `gewaesser` ([WaterCodec]), only if there are any.

const MAX_CELLS := 1000000
const MIN_CELL := 2.0
const GROUND: Array[String] = ["hoehe", "wasser", "boden"]
const MAX_CELL := 64.0


## Dictionary for `karte.json`; empty as long as the terrain is flat and unpainted.
static func encode(f: HeightField) -> Dictionary:
	if f == null or f.is_flat():
		return {}
	var out := {
		"ursprung": [f.origin.x, f.origin.y],
		"zelle": f.cell,
		"breite": f.cols,
		"tiefe": f.rows,
		"hoehe": _pack(f.heights.to_byte_array()),
		"wasser": _pack(f.water),
		"boden": _pack(f.soil),
	}
	if f.waters.has_bodies():
		out["gewaesser"] = WaterCodec.encode(f.waters)
	var works := WorksCodec.encode(f.waters.works)
	if not works.is_empty():
		out["wasserbau"] = works
	if not f.waters.harbours.is_empty():
		out[HarbourBasins.KEY] = f.waters.harbours.encode()
	return out


## Grid from [d]; null for broken data (the map is then read as flat). What is the same in
## [param known], the data of the grid [param like], is taken from there (undo).
static func decode(d: Dictionary, known: Dictionary = {}, like: HeightField = null) -> HeightField:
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
	var f := HeightField.create(Rect2(float(o[0]), float(o[1]), cols * cell, rows * cell), cell)
	if like != null and like.heights.size() == n and _same_ground(d, known):
		f.heights = like.heights.duplicate()
		f.water = like.water.duplicate()
		f.soil = like.soil.duplicate()
	elif not _unpack_ground(f, d):
		return null
	return _with_waters(f, d)


static func _same_ground(a: Dictionary, b: Dictionary) -> bool:
	return b.has("hoehe") and GROUND.all(func(k: String) -> bool: return a.get(k) == b.get(k))


static func _unpack_ground(f: HeightField, d: Dictionary) -> bool:
	var n := f.cols * f.rows
	var hb := _unpack(d.get("hoehe"), n * 4)
	f.water = _unpack(d.get("wasser"), n)
	f.soil = _unpack(d.get("boden"), n)
	f.heights = hb.to_float32_array()
	return not (hb.is_empty() or f.water.is_empty() or f.soil.is_empty())


## Adds rivers, lakes, structures and harbours; null if they are broken.
static func _with_waters(f: HeightField, d: Dictionary) -> HeightField:
	var ws := WaterCodec.decode(d.get("gewaesser"), f)
	if ws == null:
		return null
	f.waters = ws
	var works := WorksCodec.decode(d.get("wasserbau"), f)
	if works == null:
		return null
	ws.works = works
	ws.harbours = HarbourBasins.decode(d.get(HarbourBasins.KEY))
	if ws.harbours == null:
		return null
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
