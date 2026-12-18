class_name WaterCodec
extends RefCounted
## Water bodies <-> list `gelaende.gewaesser` of the map:
## `{"art": "fluss", "punkte": [[x, z, breite, tiefe, spiegel], …]}` and
## `{"art": "see", "punkt": [x, z], "pegel": y}`. Lake cells are refilled from the heights.


static func encode(w: WaterSet) -> Array:
	var out: Array = []
	for r: PackedFloat32Array in w.rivers:
		var pts: Array = []
		for i: int in range(0, r.size(), WaterSet.STRIDE):
			var p: Array = []
			for k: int in WaterSet.STRIDE:
				p.append(snappedf(r[i + k], 0.001))
			pts.append(p)
		out.append({"art": "fluss", "punkte": pts})
	for l: Dictionary in w.lakes:
		var s: Vector2 = l["punkt"]
		out.append(
			{
				"art": "see",
				"punkt": [snappedf(s.x, 0.001), snappedf(s.y, 0.001)],
				"pegel": snappedf(float(l["pegel"]), 0.001)
			}
		)
	return out


## Set from [param v] for the grid [param f]; null for broken data.
static func decode(v: Variant, f: HeightField) -> WaterSet:
	var w := WaterSet.new()
	if v == null:
		return w
	if not v is Array or (v as Array).size() > WaterSet.MAX_BODIES:
		return null
	for e: Variant in v as Array:
		if not e is Dictionary:
			return null
		var d := e as Dictionary
		match str(d.get("art", "")):
			"fluss":
				var r := _river(d.get("punkte"))
				if r.is_empty():
					return null
				w.rivers.append(r)
			"see":
				if not _lake(w, d, f):
					return null
			_:
				return null
	w.version = 1
	return w


static func _river(v: Variant) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if not v is Array or (v as Array).size() < 2 or (v as Array).size() > WaterSet.MAX_POINTS:
		return out
	var levels := PackedFloat32Array()
	for p: Variant in v as Array:
		if not p is Array or (p as Array).size() != WaterSet.STRIDE:
			return PackedFloat32Array()
		for x: Variant in p as Array:
			if not _num(x):
				return PackedFloat32Array()
		var a := p as Array
		if float(a[2]) <= 0.0 or float(a[2]) > WaterSet.MAX_WIDTH:
			return PackedFloat32Array()
		if float(a[3]) < 0.0 or float(a[3]) > WaterSet.MAX_DEPTH:
			return PackedFloat32Array()
		out.append_array(PackedFloat32Array([a[0], a[1], a[2], a[3], a[4]]))
		levels.append(float(a[4]))
	# The level never rises along the flow, whatever the file says.
	levels = WaterBed.monotone(levels)
	for i: int in levels.size():
		out[i * WaterSet.STRIDE + 4] = levels[i]
	return out


static func _lake(w: WaterSet, d: Dictionary, f: HeightField) -> bool:
	var p: Variant = d.get("punkt")
	if not p is Array or (p as Array).size() != 2 or not _num(p[0]) or not _num(p[1]):
		return false
	if not _num(d.get("pegel")):
		return false
	var seed := Vector2(float(p[0]), float(p[1]))
	var fill := WaterBed.lake(f, seed, float(d["pegel"]))
	var cells: PackedInt32Array = fill["zellen"]
	if cells.is_empty():
		w.lakes.append({"punkt": seed, "pegel": float(d["pegel"]), "zellen": cells, "box": Rect2()})
	else:
		w.add_lake(f, seed, float(fill["pegel"]), cells)
	return true


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= MapData.LIMIT
