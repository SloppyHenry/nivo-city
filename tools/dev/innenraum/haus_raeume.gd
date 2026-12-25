extends SceneTree
## Writes `resources/interiors/hausraeume.json`: where the owner of a house that is sold whole may
## put furniture, for every house that brings its own rooms and furniture (`raeume` and
## `einrichtung_json` in the model). The rules read it (Rust `hausraeume.rs`). Run after new
## models or new furniture lists:
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/haus_raeume.gd [pruefen]
## `pruefen` writes nothing and ends with 1 if the file is out of date.
##
## The table only holds sizes. Which of these houses are open is a list of its own
## (`FREIGEGEBEN` in `hausraeume.rs`), which no tool changes.
##
## Per storey, in metres of the model (x, z): `rect` the box of the rooms, `kasten` with niches
## and passages (the facade table counts from there), `boden` its floor, `tuer` x of the street
## door or null, `zu` what is no floor or taken by furniture, `decke` the same for lamps, `wand`
## stretches [wall, from, to, y0, y1] where nothing hangs (heights above the floor).

const OUT := "res://resources/interiors/hausraeume.json"
## Rooms nobody furnishes: stairs and the passage to the yard.
const OPEN_TYPES: Array[String] = ["treppenhaus", "durchfahrt"]
const CLEAR := 2.5
## Pieces lower than this lie on the floor (carpets), higher ones hang.
const FLAT := 0.06
const LOW := 0.6
const HIGH := 1.9
## A piece this close to a wall of the box hangs on it (m).
const AT_WALL := 0.12
const WALLS: Array[String] = ["-x", "+x", "-z", "+z"]


func _initialize() -> void:
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FlatDoors.UNITS))
	var lines: PackedStringArray = []
	for key: String in units:
		var counts: Array = units[key]
		if counts.size() != 1 or int(counts[0]) >= 0:
			continue
		var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		var extras := GlbMeta.extras(root)
		root.free()
		if extras.has(HouseList.EXTRA) and extras.has("raeume"):
			lines.append('\t"%s": %s' % [key, JSON.stringify(_house(extras, -int(counts[0])))])
	var text := "{\n" + ",\n".join(lines) + "\n}\n"
	print("HAUSRAEUME Modelle=%d" % lines.size())
	if OS.get_cmdline_user_args().has("pruefen"):
		var same := FileAccess.get_file_as_string(OUT) == text
		print("HAUSRAEUME %s" % ("ok" if same else "veraltet"))
		quit(0 if same else 1)
		return
	FileAccess.open(OUT, FileAccess.WRITE).store_string(text)
	quit()


static func _house(extras: Dictionary, storeys: int) -> Array:
	var rooms: Array = JSON.parse_string(str(extras["raeume"]))
	var entrances: Array = JSON.parse_string(str(extras["eingaenge_json"]))
	var groups := HouseList.read(extras)
	var out := []
	for e: int in storeys:
		var here := rooms.filter(func(r: Dictionary) -> bool: return int(r["etage"]) == e)
		var pieces := _pieces(groups, e)
		out.append(_storey(here, pieces, float(entrances[0]["x"]) if e == 0 else NAN))
	return out


static func _storey(rooms: Array, pieces: Array[Dictionary], door: float) -> Dictionary:
	var box := Rect2()
	var hull := Rect2()
	var free: Array[Rect2] = []
	var walled: Array[Rect2] = []
	var ground := float(rooms[0]["boden_z"])
	for r: Dictionary in rooms:
		var rect := _rect(r)
		hull = rect if hull.size == Vector2.ZERO else hull.merge(rect)
		var niche := bool(r.get("nische", false))
		if not str(r["typ"]) in OPEN_TYPES:
			free.append(rect)
		if niche or str(r["typ"]) == "durchfahrt":
			continue
		box = rect if box.size == Vector2.ZERO else box.merge(rect)
		walled.append(rect)
	var niches: Array[Rect2] = []
	for r: Dictionary in rooms:
		if bool(r.get("nische", false)):
			niches.append(_rect(r))
	var shut := _outside(box, free)
	var above := shut.duplicate()
	var walls := _open_walls(box, walled, niches)
	for p: Dictionary in pieces:
		var b: AABB = p["box"]
		var flat := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
		var y0 := b.position.y - ground
		var y1 := y0 + b.size.y
		if y1 > FLAT and y0 < LOW:
			shut.append(flat)
		if y1 > HIGH:
			above.append(flat)
		if y1 > FLAT:
			walls.append_array(_hung(box, flat, y0, y1))
	return {
		"rect": _list(box),
		"kasten": _list(hull),
		"boden": ground,
		"tuer": null if is_nan(door) else snappedf(door, 0.001),
		"zu": shut.map(_list),
		"decke": above.map(_list),
		"wand": walls,
	}


## Boxes of the pieces of storey [param e] in the frame of the model.
static func _pieces(groups: Array[Dictionary], e: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in groups:
		if int(g["e"]) != e:
			continue
		var piece := load(InteriorPiece.path(str(g["teil"]))) as InteriorPiece
		for xf: Transform3D in g["xfs"]:
			out.append({"teil": g["teil"], "box": xf * piece.box})
	return out


static func _rect(r: Dictionary) -> Rect2:
	var x: Array = r["x"]
	var y: Array = r["y"]
	return Rect2(float(x[0]), -float(y[1]), float(x[1]) - float(x[0]), float(y[1]) - float(y[0]))


static func _list(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.end.x, r.end.y].map(
		func(v: float) -> float: return snappedf(v, 0.001)
	)


## The parts of [param box] in none of the rooms [param free], as few rectangles.
static func _outside(box: Rect2, free: Array[Rect2]) -> Array[Rect2]:
	var xs := _cuts(box.position.x, box.end.x, free, 0)
	var zs := _cuts(box.position.y, box.end.y, free, 1)
	var out: Array[Rect2] = []
	for i: int in xs.size() - 1:
		var from := -1.0e9
		for k: int in zs.size():
			var solid := false
			if k < zs.size() - 1:
				var mid := Vector2(xs[i] + xs[i + 1], zs[k] + zs[k + 1]) * 0.5
				solid = not free.any(func(r: Rect2) -> bool: return r.has_point(mid))
			if solid and from < -1.0e8:
				from = zs[k]
			elif not solid and from > -1.0e8:
				_join(out, Rect2(xs[i], from, xs[i + 1] - xs[i], zs[k] - from))
				from = -1.0e9
	return out


## Adds [param r] to [param out], widening the strip left of it if it is as deep.
static func _join(out: Array[Rect2], r: Rect2) -> void:
	for i: int in out.size():
		var o := out[i]
		var next := is_equal_approx(o.end.x, r.position.x)
		if (
			next
			and is_equal_approx(o.position.y, r.position.y)
			and is_equal_approx(o.end.y, r.end.y)
		):
			out[i] = o.merge(r)
			return
	out.append(r)


static func _cuts(from: float, to: float, rects: Array[Rect2], axis: int) -> PackedFloat64Array:
	var out := PackedFloat64Array([from, to])
	for r: Rect2 in rects:
		for v: float in [r.position[axis], r.end[axis]]:
			if v > from and v < to and not out.has(v):
				out.append(v)
	out.sort()
	return out


## Stretches of the four walls of [param box] with no wall of a room behind them: where the room
## ends earlier, or a niche opens.
static func _open_walls(box: Rect2, rooms: Array[Rect2], niches: Array[Rect2]) -> Array:
	var out := []
	for w: int in WALLS.size():
		var across := 0 if w < 2 else 1
		var along := 1 - across
		var line := box.position[across] if w % 2 == 0 else box.end[across]
		var cuts := _cuts(box.position[along], box.end[along], rooms + niches, along)
		for i: int in cuts.size() - 1:
			var p := Vector2.ZERO
			p[along] = (cuts[i] + cuts[i + 1]) * 0.5
			p[across] = line + (0.05 if w % 2 == 0 else -0.05)
			var inside := rooms.any(func(r: Rect2) -> bool: return r.has_point(p))
			p[across] = line + (-0.05 if w % 2 == 0 else 0.05)
			if not inside or niches.any(func(r: Rect2) -> bool: return r.has_point(p)):
				out.append([WALLS[w], _r(cuts[i]), _r(cuts[i + 1]), 0.0, CLEAR])
	return out


## Where a piece at [param flat] takes up the walls of [param box].
static func _hung(box: Rect2, flat: Rect2, y0: float, y1: float) -> Array:
	var out := []
	var gaps := [
		flat.position.x - box.position.x,
		box.end.x - flat.end.x,
		flat.position.y - box.position.y,
		box.end.y - flat.end.y
	]
	for w: int in WALLS.size():
		if absf(gaps[w]) < AT_WALL and flat.intersects(box.grow(AT_WALL)):
			var along := 1 if w < 2 else 0
			var from := _r(flat.position[along])
			out.append([WALLS[w], from, _r(flat.end[along]), _r(maxf(y0, 0.0)), _r(y1)])
	return out


static func _r(v: float) -> float:
	return snappedf(v, 0.001)
