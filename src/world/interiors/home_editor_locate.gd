class_name HomeEditorLocate
extends RefCounted
## Where a piece would go under the pointer: on the floor grid, flush to walls and to the
## edges and centres of neighbours (with guide lines), on a wall at usual heights, or on top
## of a table, chest or shelf, or at the ceiling above the spot.
## Alt ([member HomeEditorCtx.free]) switches snapping off.


## `{ok, pos: Vector3, rot: int, wand: String, auf: String, guides: Array}`;
## ok is false when the pointer is off the floor and the walls.
## [param ignore]: uids that move along (not neighbours, not carriers).
static func piece(
	ctx: HomeEditorCtx, screen: Vector2, teil: String, rot: int, wall_y: float, ignore: Array
) -> Dictionary:
	var def := ctx.def_of(teil)
	if str(def.get("montage", "boden")) == "wand":
		return _on_wall(ctx, screen, def, wall_y)
	var p: Variant = ctx.floor_point(screen)
	if p == null:
		return {"ok": false}
	return floor_at(ctx, p as Vector3, teil, rot, ignore)


static func _on_wall(
	ctx: HomeEditorCtx, screen: Vector2, def: Dictionary, wall_y: float
) -> Dictionary:
	var r := ctx.ray(screen)
	var snap := ctx.grid_on and not ctx.free
	var hit := HomeEditorSnap.snap_wall(r[0], r[1], def, ctx.room_size, ctx.room_h, wall_y, snap)
	if hit.is_empty():
		return {"ok": false}
	var pos: Vector3 = hit["pos"]
	if not ctx.free:
		pos.y = HomeEditorSnap.snap_wall_height(pos.y, float(def.get("hoehe", 0.6)))
	return {
		"ok": true,
		"pos": pos,
		"rot": int(hit["rot"]),
		"wand": str(hit["wand"]),
		"auf": "",
		"guides": []
	}


## Floor (or carrier) spot for [param teil] near local point [param p].
static func floor_at(
	ctx: HomeEditorCtx, p: Vector3, teil: String, rot: int, ignore: Array
) -> Dictionary:
	var def := ctx.def_of(teil)
	var carrier := HomeEditorCarry.carrier_at(ctx, p, def, ignore)
	if not carrier.is_empty():
		return HomeEditorCarry.on_top(ctx, p, def, rot, carrier)
	var pos := HomeEditorSnap.snap_floor(p, def, rot, ctx.room_size, ctx.grid_on, ctx.free)
	var guides: Array = []
	if not ctx.free:
		var res := HomeEditorSnap.snap_neighbors(
			pos, HomeEditorSnap.half_size(def, rot), _neighbors(ctx, def, ignore)
		)
		pos = _inside(ctx, res["pos"] as Vector3, def, rot)
		guides = res["guides"]
	var out := {"ok": true, "pos": pos, "rot": rot, "wand": "", "auf": "", "guides": guides}
	return HomeCeiling.lift(out, ctx.ceiling_y) if HomeCeiling.hangs(def) else out


## Floor footprints of the other pieces on the same layer.
static func _neighbors(ctx: HomeEditorCtx, def: Dictionary, ignore: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var layer := str(def.get("montage", "boden"))
	for raw: Variant in ctx.pieces():
		var o := raw as Dictionary
		if ignore.has(str(o.get("uid", ""))) or not str(o.get("auf", "")).is_empty():
			continue
		var odef := ctx.def_of(str(o.get("teil", "")))
		var olayer := str(odef.get("montage", "boden"))
		if olayer == "wand" or (olayer != layer and [olayer, layer].has("teppich")):
			continue
		out.append(HomeEditorSnap.footprint(o, odef))
	return out


static func _inside(ctx: HomeEditorCtx, pos: Vector3, def: Dictionary, rot: int) -> Vector3:
	var half := HomeEditorSnap.half_size(def, rot)
	var mx := maxf(ctx.room_size.x * 0.5 - half.x, 0.0)
	var mz := maxf(ctx.room_size.y * 0.5 - half.y, 0.0)
	return Vector3(clampf(pos.x, -mx, mx), pos.y, clampf(pos.z, -mz, mz))


## Server action that puts [param teil] at the located spot [param at].
static func place_action(teil: String, at: Dictionary, farbe: String) -> Dictionary:
	var pos: Vector3 = at["pos"]
	return {
		"art": "setzen",
		"teil": teil,
		"x": pos.x,
		"y": pos.y,
		"z": pos.z,
		"rot": int(at["rot"]),
		"farbe": farbe,
		"wand": str(at.get("wand", "")),
		"auf": str(at.get("auf", "")),
	}
