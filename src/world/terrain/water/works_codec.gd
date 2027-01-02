class_name WorksCodec
extends RefCounted
## Water structures <-> map key `gelaende.wasserbau`:
## `{"stufe": m, "bauwerke": [{"art", "punkte": [[x, z], …], "krone", "pegel", "tiefe", …}]}`.
## Walls and quays add "seite" (±1), basins "offen" (edge indices without wall), dams
## "strasse" (bool). A dam's lake is refilled from the heights on load. `leitern`: ladders on the
## walls ([WaterLadders]), [[x, z, degrees, krone, pegel], …].


## Dictionary for the map; empty if there is nothing to store.
static func encode(w: WaterWorks) -> Dictionary:
	if w.is_empty() and is_equal_approx(w.step, WaterWorks.STEP):
		return {}
	var out: Array = []
	for d: Dictionary in w.list:
		var pts: Array = []
		for p: Vector2 in d["punkte"] as PackedVector2Array:
			pts.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01)])
		var e := {"art": d["art"], "punkte": pts}
		for k: String in ["krone", "pegel", "tiefe"]:
			e[k] = snappedf(float(d[k]), 0.001)
		match str(d["art"]):
			"mauer", "kai":
				e["seite"] = 1 if float(d["seite"]) > 0.0 else -1
			"becken":
				var open: Array = []
				var flags: PackedByteArray = d.get("offen", PackedByteArray())
				for i: int in flags.size():
					if flags[i]:
						open.append(i)
				e["offen"] = open
			"staumauer":
				e["strasse"] = bool(d.get("strasse", false))
		out.append(e)
	var all := {"stufe": snappedf(w.step, 0.01), "bauwerke": out}
	if not w.ladders.is_empty():
		all["leitern"] = WaterLadders.encode(w.ladders)
	return all


## Structures from [param v] on grid [param f]; null for broken data.
static func decode(v: Variant, f: HeightField) -> WaterWorks:
	var w := WaterWorks.new()
	if v == null:
		return w
	if not v is Dictionary:
		return null
	var d := v as Dictionary
	var step: Variant = d.get("stufe", WaterWorks.STEP)
	var list: Variant = d.get("bauwerke", [])
	if not _num(step) or float(step) <= 0.0 or float(step) > 100.0:
		return null
	if not list is Array or (list as Array).size() > WaterWorks.MAX_WORKS:
		return null
	var ladders: Variant = WaterLadders.decode(d.get("leitern", []))
	if ladders == null:
		return null
	w.ladders.assign(ladders)
	w.step = float(step)
	for e: Variant in list as Array:
		var one := _work(e)
		if one.is_empty():
			return null
		if str(one["art"]) == "staumauer":
			WorksBuild.fill_dam(f, one)
		w.add(one)
	return w


static func _work(e: Variant) -> Dictionary:
	if not e is Dictionary or not WaterWorks.KINDS.has(str((e as Dictionary).get("art", ""))):
		return {}
	var d := e as Dictionary
	var kind := str(d["art"])
	var pts := _points(d.get("punkte"), 3 if kind == "becken" else 2)
	if pts.is_empty():
		return {}
	for k: String in ["krone", "pegel", "tiefe"]:
		if not _num(d.get(k)):
			return {}
	var out := {
		"art": kind,
		"punkte": pts,
		"krone": float(d["krone"]),
		"pegel": float(d["pegel"]),
		"tiefe": clampf(float(d["tiefe"]), 0.0, WaterSet.MAX_DEPTH),
		"seite": 1.0 if float(d.get("seite", 1)) > 0.0 else -1.0,
		"strasse": d.get("strasse", false) == true,
	}
	if kind == "staumauer" and pts.size() != 2:
		return {}
	var open := PackedByteArray()
	open.resize(pts.size())
	var ol: Variant = d.get("offen", [])
	if not ol is Array:
		return {}
	for i: Variant in ol as Array:
		if not _num(i) or int(i) < 0 or int(i) >= pts.size():
			return {}
		open[int(i)] = 1
	out["offen"] = open
	return out


static func _points(v: Variant, least: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not v is Array or (v as Array).size() < least or (v as Array).size() > WaterWorks.MAX_POINTS:
		return out
	for p: Variant in v as Array:
		if not p is Array or (p as Array).size() != 2 or not _num(p[0]) or not _num(p[1]):
			return PackedVector2Array()
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _num(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) <= MapData.LIMIT
