class_name HomeEditorPick
extends RefCounted
## Picking in the apartment editor: piece or interior wall under the pointer, pieces inside
## a screen rectangle, and the sell actions of a group (riders go with their carrier).

## Pixels the pointer must travel before a press becomes a drag.
const DRAG_START := 4.0


## Piece uid under [param screen] ("" = none).
static func piece_at(ctx: HomeEditorCtx, screen: Vector2) -> String:
	var r := ctx.ray(screen)
	return HomeEditorSnap.pick_piece(r[0], r[1], ctx.pieces(), ctx.defs)


## Interior wall uid under [param screen] ("" = none).
static func wall_at(ctx: HomeEditorCtx, screen: Vector2, height: float) -> String:
	var r := ctx.ray(screen)
	var best := ""
	var best_d := INF
	for raw: Variant in ctx.state.get("waende", []):
		var w := raw as Dictionary
		var lo := Vector3(
			minf(float(w["x0"]), float(w["x1"])) - 0.12,
			HomeEditorSnap.FLOOR_Y,
			minf(float(w["z0"]), float(w["z1"])) - 0.12
		)
		var hi := Vector3(
			maxf(float(w["x0"]), float(w["x1"])) + 0.12,
			HomeEditorSnap.FLOOR_Y + height,
			maxf(float(w["z0"]), float(w["z1"])) + 0.12
		)
		var hit: Variant = AABB(lo, hi - lo).intersects_ray(r[0], r[1])
		if hit is Vector3 and r[0].distance_squared_to(hit as Vector3) < best_d:
			best_d = r[0].distance_squared_to(hit as Vector3)
			best = str(w["uid"])
	return best


static func wall(ctx: HomeEditorCtx, uid: String) -> Dictionary:
	for raw: Variant in ctx.state.get("waende", []):
		if str((raw as Dictionary).get("uid", "")) == uid:
			return raw as Dictionary
	return {}


## Pieces whose centre shows inside the screen rectangle [param rect].
static func in_rect(ctx: HomeEditorCtx, rect: Rect2) -> Array[String]:
	var out: Array[String] = []
	for raw: Variant in ctx.pieces():
		var p := raw as Dictionary
		var g := ctx.frame.to_global(HomeEditorCtx.pos_of(p))
		if ctx.cam.is_position_behind(g):
			continue
		if rect.has_point(ctx.cam.unproject_position(g)):
			out.append(str(p["uid"]))
	return out


## Without the pieces whose carrier is in the group too (they leave with it).
static func heads(ctx: HomeEditorCtx, uids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for uid: String in uids:
		if not uids.has(str(ctx.piece(uid).get("auf", ""))):
			out.append(uid)
	return out


static func sell_actions(ctx: HomeEditorCtx, uids: Array[String]) -> Array:
	var out: Array = []
	for uid: String in heads(ctx, uids):
		out.append({"art": "entfernen", "uid": uid})
	return out


## Screen rectangle between two points.
static func rect_of(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a.min(b), (a - b).abs())
