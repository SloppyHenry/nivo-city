class_name HomeUse
extends Node
## Using furniture in a home (not in the editor): near a sofa, bed, lamp, TV, radio or fridge
## a hint shows the action, F / E asks the server ([signal use_requested]). The server's room
## state (`an`, `belegt`) drives what everyone sees: lamps glow, TVs show a picture, players
## sit or lie on their seat. Walking off a seat stands up. Mirrors stay with [HomeMirror].

signal use_requested(uid: String)

const REACH := 1.1
const STAND_OFF := 0.45
const ACTIONS := {
	"sitzen": "Hinsetzen",
	"schlafen": "Schlafen",
	"lampe": "Licht an/aus",
	"fernseher": "Fernseher an/aus",
	"radio": "Radio an/aus",
	"kuehlschrank": "Snack nehmen",
}

var home: InteriorHome
var editor: HomeEditor
var others: RemotePlayers
var my_id := ""
var avatar_source: Callable = func() -> AvatarController: return null
var hint := Label.new()
var target: Dictionary = {}
var _seat_uid := ""
var _seat_at := Vector3.INF
var _state: Dictionary = {}
var _remote_sat: Array[String] = []


func _ready() -> void:
	hint.visible = false
	hint.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	hint.add_theme_constant_override("outline_size", 4)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position.y -= 110


func _physics_process(_delta: float) -> void:
	var av: AvatarController = avatar_source.call()
	if av == null or home == null or not home.is_inside() or editor.active:
		target = {}
		hint.visible = false
		return
	if not _seat_uid.is_empty() and av.global_position.distance_to(_seat_at) > STAND_OFF:
		var uid := _seat_uid
		_seat_uid = ""
		HomeUseLook.pose(av.body, "", null)
		use_requested.emit(uid)
	target = nearest(av.global_position)
	var text := action_text(target)
	hint.visible = not text.is_empty() and _seat_uid.is_empty() and not _busy(av)
	if hint.visible and str(hint.get_meta("text", "")) != text:
		hint.set_meta("text", text)
		InputHint.attach(hint, "F / E: " + text, "X: " + text)


func _unhandled_input(event: InputEvent) -> void:
	if (
		target.is_empty()
		or home == null
		or editor.active
		or not hint.visible and _seat_uid.is_empty()
	):
		return
	var k := event as InputEventKey
	var e_key := k != null and k.pressed and not k.echo and k.physical_keycode == KEY_E
	if not event.is_action_pressed("interact") and not e_key:
		return
	get_viewport().set_input_as_handled()
	use_requested.emit(_seat_uid if not _seat_uid.is_empty() else str(target["uid"]))


## Closest usable piece within reach of [param at] (global): `{uid, teil, nutzung, node}`.
func nearest(at: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := REACH
	var usage := HomeUseDesk.usage()
	for uid: String in home.furnishing.piece_nodes:
		var node := home.furnishing.piece_nodes[uid] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var piece: Dictionary = node.get_meta("piece", {})
		var use := str(usage.get(str(piece.get("teil", "")), ""))
		if not ACTIONS.has(use):
			continue
		var d := Vector2(at.x, at.z).distance_to(
			Vector2(node.global_position.x, node.global_position.z)
		)
		var reach := best_d + _half(str(piece["teil"]))
		if d < reach:
			best_d = d - _half(str(piece["teil"]))
			best = {"uid": uid, "teil": piece["teil"], "nutzung": use, "node": node}
	return best


func action_text(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	var use := str(t["nutzung"])
	var on := str(t["uid"]) in (_state.get("an", []) as Array)
	match use:
		"lampe":
			return "Licht aus" if on else "Licht an"
		"fernseher":
			return "Fernseher aus" if on else "Fernseher an"
		"radio":
			return "Radio aus" if on else "Radio an"
	var who := str((_state.get("belegt", {}) as Dictionary).get(str(t["uid"]), ""))
	return "Besetzt" if not who.is_empty() and who != my_id else str(ACTIONS[use])


## The server's room [param state]: lamps, TVs, who sits or lies where.
func apply_state(state: Dictionary) -> void:
	_state = state
	if home == null:
		return
	var on: Array = state.get("an", [])
	var usage := HomeUseDesk.usage()
	for uid: String in home.furnishing.piece_nodes:
		var node := home.furnishing.piece_nodes[uid] as Node3D
		if node != null and is_instance_valid(node):
			var piece: Dictionary = node.get_meta("piece", {})
			var teil := str(piece.get("teil", ""))
			var mood := HomeMood.light_of(state, uid)
			HomeUseLook.show(node, str(usage.get(teil, "")), uid in on, mood)
			if teil.contains("neonschild"):
				HomeMood.show_sign(node, state, uid)
	_poses(state.get("belegt", {}))


func _poses(belegt: Dictionary) -> void:
	var av: AvatarController = avatar_source.call()
	var mine := ""
	for who: String in _remote_sat:
		if not who in belegt.values() and others != null and others.figure(who) != null:
			HomeUseLook.pose(others.figure(who).body, "", null)
	_remote_sat.clear()
	var usage := HomeUseDesk.usage()
	for uid: String in belegt:
		var node := home.furnishing.piece_nodes.get(uid) as Node3D
		if node == null:
			continue
		var who := str(belegt[uid])
		var kind := str(
			usage.get(str((node.get_meta("piece", {}) as Dictionary).get("teil", "")), "")
		)
		if who == my_id:
			mine = uid
			if av != null and _seat_uid != uid:
				_seat_uid = uid
				av.global_position = HomeUseLook.seat_point(node)
				av.yaw = HomeUseLook.seat_yaw(node)
				av.rotation = Vector3(0.0, av.yaw, 0.0)
				_seat_at = av.global_position
				HomeUseLook.pose(av.body, kind, node)
		elif others != null and others.figure(who) != null:
			HomeUseLook.pose(others.figure(who).body, kind, node)
			_remote_sat.append(who)
	if mine.is_empty() and not _seat_uid.is_empty():
		_seat_uid = ""
		if av != null:
			HomeUseLook.pose(av.body, "", null)


func _busy(av: AvatarController) -> bool:
	return home.at_door(av.position) or home.at_editor_trigger(av.position, av.yaw)


static func _half(teil: String) -> float:
	for d: Dictionary in HomeRules.catalog().get("moebel", []):
		if str(d.get("id", "")) == teil:
			return maxf(float(d.get("breite", 0.5)), float(d.get("tiefe", 0.5))) * 0.5
	return 0.3
