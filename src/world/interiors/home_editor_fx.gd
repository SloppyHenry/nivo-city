class_name HomeEditorFx
extends RefCounted
## Feedback of the apartment editor around the server round trip: the selection's outline
## and footprints, the spring of pieces that just landed, the dissolve of sold ones, nodes
## put back after a refusal, and the camera buttons.

## Tools a house with rooms of its own has no use for.
const WALL_TOOLS: Array[StringName] = [&"wand", &"oeffnung", &"flaeche"]


## Whether tool [param id] is not for this home: says so and stays with [param old].
static func keeps_off(ctx: HomeEditorCtx, id: StringName, old: StringName) -> bool:
	if not ctx.house or not id in WALL_TOOLS:
		return false
	ctx.dock.toast("Wände, Türen und Tapeten gehören hier zum Haus")
	ctx.dock.set_tool(old)
	return true


## Outline and footprints of the selection (wall selection: footprint of the wall).
static func mark_selection(ctx: HomeEditorCtx) -> void:
	var nodes: Array[Node3D] = []
	var boxes: Array = []
	for uid: String in ctx.selection:
		var p := ctx.piece(uid)
		var n := ctx.piece_node(uid)
		if n != null:
			nodes.append(n)
		var def := ctx.def_of(str(p.get("teil", "")))
		var pos := HomeEditorCtx.pos_of(p)
		var w := str(p.get("wand", ""))
		boxes.append(
			HomeEditorMarks.box_of(def, pos, int(p.get("rot", 0)), w, HomeEditorMarks.PICKED)
		)
	if not ctx.wall_uid.is_empty():
		var w := HomeEditorPick.wall(ctx, ctx.wall_uid)
		if not w.is_empty():
			boxes.append(_wall_box(w))
	ctx.visuals.marks.outline(nodes)
	ctx.visuals.marks.set_boxes(&"selection", boxes)


static func wall_mid(ctx: HomeEditorCtx, uid: String) -> Vector3:
	var w := HomeEditorPick.wall(ctx, uid)
	if w.is_empty():
		return Vector3.ZERO
	var x := (float(w["x0"]) + float(w["x1"])) * 0.5
	return Vector3(x, HomeEditorSnap.FLOOR_Y, (float(w["z0"]) + float(w["z1"])) * 0.5)


static func _wall_box(w: Dictionary) -> Array:
	var a := Vector2(float(w["x0"]), float(w["z0"]))
	var b := Vector2(float(w["x1"]), float(w["z1"]))
	var c := (a + b) * 0.5
	var size := Vector3(maxf(absf(b.x - a.x), 0.2), 0.01, maxf(absf(b.y - a.y), 0.2))
	return [Vector3(c.x, HomeEditorSnap.FLOOR_Y + 0.012, c.y), size, HomeEditorMarks.PICKED]


## Pieces that are new or moved since [param old] spring a little.
static func after_change(ctx: HomeEditorCtx, old: Dictionary) -> void:
	var before := {}
	for raw: Variant in old.get("moebel", []):
		var p := raw as Dictionary
		before[str(p.get("uid", ""))] = p
	for raw: Variant in ctx.pieces():
		var p := raw as Dictionary
		var uid := str(p.get("uid", ""))
		var was: Variant = before.get(uid)
		if was == null or _moved(was as Dictionary, p):
			HomeEditorMarks.bounce(ctx.piece_node(uid))


static func _moved(a: Dictionary, b: Dictionary) -> bool:
	for k: String in ["x", "y", "z", "rot", "farbe", "motiv"]:
		if str(a.get(k, "")) != str(b.get(k, "")):
			return true
	return false


## A sold piece (and what stands on it) dissolves.
static func dissolve(ctx: HomeEditorCtx, uid: String) -> void:
	var p := ctx.piece(uid)
	ctx.visuals.pulse(HomeEditorCtx.pos_of(p), true)
	for u: String in [uid] + HomeEditorCarry.riders(ctx, uid):
		ctx.visuals.marks.dissolve(ctx.piece_node(u))


## After a refusal: every node back where the state has it.
static func resync(ctx: HomeEditorCtx) -> void:
	for raw: Variant in ctx.pieces():
		var p := raw as Dictionary
		var n := ctx.piece_node(str(p.get("uid", "")))
		if n != null:
			n.visible = true
			n.position = HomeEditorCtx.pos_of(p)
			n.rotation.y = int(p.get("rot", 0)) * PI * 0.5
	ctx.cam.refresh_cut()


static func camera(ctx: HomeEditorCtx, action: StringName) -> void:
	var cam := ctx.cam
	match action:
		&"turn_left":
			cam.turn(-90.0)
		&"turn_right":
			cam.turn(90.0)
		&"top":
			cam.toggle_top()
			ctx.dock.set_camera_lit(&"top", cam.top_view)
		&"walls":
			var label := cam.cycle_walls()
			ctx.dock.toast("Wände: " + label)
			ctx.dock.camera_tip(&"walls", "Wände: %s (V)" % label)
		&"focus":
			focus(ctx)
		&"zoom_in":
			cam.zoom_step(-2.0)
		&"zoom_out":
			cam.zoom_step(2.0)
		&"reset":
			cam.reset_view()


## Glides to the selection (or the room centre).
static func focus(ctx: HomeEditorCtx) -> void:
	if ctx.selection.is_empty():
		ctx.cam.reset_view()
		return
	var sum := Vector3.ZERO
	for uid: String in ctx.selection:
		var p := ctx.piece(uid)
		sum += HomeCeiling.foot(ctx.def_of(str(p.get("teil", ""))), HomeEditorCtx.pos_of(p))
	ctx.cam.focus_on(sum / float(ctx.selection.size()) + Vector3(0.0, 0.4, 0.0))


static func set_grid(ctx: HomeEditorCtx, on: bool) -> void:
	ctx.grid_on = on
	ctx.visuals.set_grid_visible(on)
	ctx.dock.toast("Raster: an" if on else "Raster: aus")
