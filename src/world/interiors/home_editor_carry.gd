class_name HomeEditorCarry
extends RefCounted
## Small decor, lamps and plants on top of tables, chests and shelves: finds the carrier
## under the pointer and the spot on its top. The catalog says who may stand on what
## ("aufstellbar", "ablage"); whether the spot is free decide the Rust rules.

const CENTER_SNAP := 0.08


static func can_stand_on_top(def: Dictionary) -> bool:
	return bool(def.get("aufstellbar", false))


static func top_of(def: Dictionary) -> float:
	return float(def.get("ablage", 0.0))


## Highest carrier whose top lies under local point [param p] (`{}` if none):
## `{uid, rect: Rect2, top: float}`.
static func carrier_at(
	ctx: HomeEditorCtx, p: Vector3, def: Dictionary, ignore: Array
) -> Dictionary:
	if not can_stand_on_top(def):
		return {}
	var best := {}
	for raw: Variant in ctx.pieces():
		var o := raw as Dictionary
		var uid := str(o.get("uid", ""))
		var odef := ctx.def_of(str(o.get("teil", "")))
		if ignore.has(uid) or top_of(odef) <= 0.0 or not str(o.get("auf", "")).is_empty():
			continue
		var r := HomeEditorSnap.footprint(o, odef)
		if not r.has_point(Vector2(p.x, p.z)):
			continue
		var top := float(o.get("y", HomeEditorSnap.FLOOR_Y)) + top_of(odef)
		if best.is_empty() or top > float(best["top"]):
			best = {"uid": uid, "rect": r, "top": top}
	return best


## Spot on the carrier's top: inside its footprint, pulled to its centre lines.
static func on_top(
	ctx: HomeEditorCtx, p: Vector3, def: Dictionary, rot: int, carrier: Dictionary
) -> Dictionary:
	var r: Rect2 = carrier["rect"]
	var half := HomeEditorSnap.half_size(def, rot)
	var c := r.get_center()
	var x := _clamp_in(p.x, r.position.x + half.x, r.end.x - half.x, c.x)
	var z := _clamp_in(p.z, r.position.y + half.y, r.end.y - half.y, c.y)
	var top := float(carrier["top"])
	var guides: Array = []
	if not ctx.free:
		if absf(x - c.x) < CENTER_SNAP:
			x = c.x
			guides.append([Vector3(c.x, top, r.position.y), Vector3(c.x, top, r.end.y)])
		if absf(z - c.y) < CENTER_SNAP:
			z = c.y
			guides.append([Vector3(r.position.x, top, c.y), Vector3(r.end.x, top, c.y)])
	return {
		"ok": true,
		"pos": Vector3(x, top, z),
		"rot": rot,
		"wand": "",
		"auf": str(carrier["uid"]),
		"guides": guides,
	}


static func _clamp_in(v: float, lo: float, hi: float, centre: float) -> float:
	return centre if lo > hi else clampf(v, lo, hi)


## Pieces standing on [param uid].
static func riders(ctx: HomeEditorCtx, uid: String) -> Array[String]:
	var out: Array[String] = []
	for raw: Variant in ctx.pieces():
		var o := raw as Dictionary
		if str(o.get("auf", "")) == uid:
			out.append(str(o.get("uid", "")))
	return out
