class_name HomeEditorDrag
extends RefCounted
## Dragging selected pieces: the lead piece follows the pointer with the same snapping as
## placing, the others keep their distance, pieces on top ride along. The real nodes move
## as preview (copies with Alt); footprints turn red with the reason when the Rust rules
## refuse. Release sends the moves (or purchases), Esc puts everything back.

var ctx: HomeEditorCtx
var uids: Array[String] = []
var copy := false
var rot := 0
var _lead: Dictionary = {}
var _grab := Vector3.ZERO
var _delta := Vector3.ZERO
var _at: Dictionary = {}
var _verdict: Dictionary = {}
var _nodes: Dictionary = {}
var _copies: Array[Node3D] = []


func _init(p_ctx: HomeEditorCtx, p_uids: Array[String], p_copy: bool, press: Vector2) -> void:
	ctx = p_ctx
	uids = HomeEditorPick.heads(ctx, p_uids)
	if uids.size() > 1:  # wall pieces only move alone
		var floor_only := uids.filter(func(u: String) -> bool: return not _on_wall(u))
		uids.assign(floor_only if not floor_only.is_empty() else [uids[0]])
	copy = p_copy
	_lead = ctx.piece(uids[0])
	rot = int(_lead.get("rot", 0))
	var fp: Variant = ctx.floor_point(press)
	_grab = HomeEditorCtx.pos_of(_lead) - (fp as Vector3 if fp != null else Vector3.ZERO)
	_grab.y = 0.0
	for uid: String in _moving():
		var n := ctx.piece_node(uid)
		if n == null:
			continue
		if copy:
			var c := n.duplicate(0) as Node3D
			n.get_parent().add_child(c)
			_copies.append(c)
			n = c
		_nodes[uid] = n


func _on_wall(uid: String) -> bool:
	return not str(ctx.piece(uid).get("wand", "")).is_empty()


## Group and their riders (copies leave the riders behind).
func _moving() -> Array[String]:
	var out: Array[String] = uids.duplicate()
	if copy:
		return out
	for uid: String in uids:
		for r: String in HomeEditorCarry.riders(ctx, uid):
			if not out.has(r):
				out.append(r)
	return out


func motion(screen: Vector2) -> void:
	var teil := str(_lead["teil"])
	var wall := str(ctx.def_of(teil).get("montage", "boden")) == "wand"
	if wall:
		_at = HomeEditorLocate.piece(ctx, screen, teil, rot, float(_lead["y"]), _moving())
	else:
		var fp: Variant = ctx.floor_point(screen)
		if fp == null:
			return
		_at = HomeEditorLocate.floor_at(ctx, (fp as Vector3) + _grab, teil, rot, _moving())
	if not bool(_at.get("ok", false)):
		return
	_delta = (_at["pos"] as Vector3) - HomeEditorCtx.pos_of(_lead)
	_verdict = ctx.check(actions())
	_show()


func _show() -> void:
	var ok := valid()
	var boxes: Array = []
	var col := HomeEditorMarks.OK if ok else HomeEditorMarks.BAD
	for uid: String in _nodes:
		var p := ctx.piece(uid)
		var n := _nodes[uid] as Node3D
		var lead := uid == str(_lead["uid"])
		var pos := (_at["pos"] as Vector3) if lead else HomeEditorCtx.pos_of(p) + _delta
		var r := int(_at["rot"]) if lead else int(p.get("rot", 0))
		n.position = HomeCeiling.node_pos(str(p["teil"]), pos)
		n.rotation.y = r * PI * 0.5
		var wand := str(_at["wand"]) if lead else str(p.get("wand", ""))
		boxes.append(HomeEditorMarks.box_of(ctx.def_of(str(p["teil"])), pos, r, wand, col))
	ctx.visuals.marks.set_boxes(&"ghost", boxes)
	ctx.visuals.marks.set_guides(_at.get("guides", []) as Array)


func valid() -> bool:
	return not _at.is_empty() and str(_verdict.get("fehler", "")).is_empty()


func reason() -> String:
	return str(_verdict.get("fehler", ""))


## Moves (or purchases with Alt) of the group; the piece in front goes first so the group
## does not bump into itself.
func actions() -> Array:
	var order: Array[String] = uids.duplicate()
	var d := Vector2(_delta.x, _delta.z)
	order.sort_custom(
		func(a: String, b: String) -> bool:
			var pa := ctx.piece(a)
			var pb := ctx.piece(b)
			return (
				Vector2(float(pa["x"]), float(pa["z"])).dot(d)
				> Vector2(float(pb["x"]), float(pb["z"])).dot(d)
			)
	)
	var out: Array = []
	for uid: String in order:
		var p := ctx.piece(uid)
		var a := HomeEditorCtx.move_action(p)
		if uid == str(_lead["uid"]):
			var pos: Vector3 = _at["pos"]
			a.merge({"x": pos.x, "y": pos.y, "z": pos.z, "rot": int(_at["rot"])}, true)
			a["wand"] = str(_at["wand"])
			a["auf"] = str(_at.get("auf", ""))
		else:
			a.merge({"x": float(p["x"]) + _delta.x, "z": float(p["z"]) + _delta.z}, true)
			a["auf"] = str(p.get("auf", ""))
		if copy:
			a.erase("uid")
			a["art"] = "setzen"
			a["teil"] = str(p["teil"])
		out.append(a)
	return out


## Counter actions of [method actions] (moves back; purchases are filled in by the history).
func undo_actions() -> Array:
	var out: Array = []
	for a: Dictionary in actions():
		if copy:
			out.push_front({"art": "zuruecknehmen", "ziel": "?"})
		else:
			out.push_front(HomeEditorCtx.move_action(ctx.piece(str(a["uid"]))))
	return out


func turn(dir: int) -> void:
	if str(_at.get("wand", "")).is_empty():
		rot = posmod(rot + dir, 4)


## Total price of the copies (Alt).
func cost() -> int:
	return int(_verdict.get("kosten", 0)) if copy else 0


## Puts every node back where the state has it and removes the copies.
func restore() -> void:
	for c: Node3D in _copies:
		c.queue_free()
	_copies.clear()
	if not copy:
		for uid: String in _nodes:
			var p := ctx.piece(uid)
			var n := _nodes[uid] as Node3D
			if is_instance_valid(n) and not p.is_empty():
				n.position = HomeEditorCtx.node_pos(p)
				n.rotation.y = int(p.get("rot", 0)) * PI * 0.5
	_nodes.clear()
	ctx.visuals.marks.clear_boxes(&"ghost")
	ctx.visuals.marks.set_guides([])
