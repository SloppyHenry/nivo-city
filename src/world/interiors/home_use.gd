class_name HomeUse
extends Node
## Using furniture in a home (not in the editor): near a sofa, bed, lamp, TV, radio, stove or fridge
## a hint shows the action, F / E asks the server ([signal use_requested]). The server's room
## state (`an`, `belegt`) drives what everyone sees: lamps glow, TVs show a picture, players
## sit or lie on their seat. Walking off a seat stands up. Mirrors stay with [HomeMirror].

signal use_requested(uid: String)

## Largest distance (m) from the figure to a piece's footprint edge, plus the facing bias.
const REACH := 0.9
## Stick or keys beyond this while seated: the figure stands up and walks off.
const WALK_OFF := 0.25
const ACTIONS := {
	"sitzen": "Hinsetzen",
	"schlafen": "Schlafen",
	"lampe": "Licht an/aus",
	"fernseher": "Fernseher an/aus",
	"radio": "Radio an/aus",
	"kuehlschrank": "Snack nehmen",
	"herd": "Herd an/aus",
}

var home: InteriorHome
var editor: HomeEditor
var others: RemotePlayers
var my_id := ""
var avatar_source: Callable = func() -> AvatarController: return null
## The prompt ([ActionPrompt.use_key]); its verb is [member _verb].
var hint: ActionPrompt
var target: Dictionary = {}
var _verb := ""
var _marker: MeshInstance3D
var _seat_uid := ""
var _seat_at := Vector3.INF
var _state: Dictionary = {}
var _remote_sat: Array[String] = []


func _init() -> void:
	hint = ActionPrompt.use_key("MoebelHinweis", func() -> String: return _verb)
	_marker = HomeUseAim.marker()
	add_child(_marker)
	add_to_group(EscapeChain.GROUP)


func _physics_process(_delta: float) -> void:
	var av: AvatarController = avatar_source.call()
	if av == null or home == null or not home.is_inside() or editor.active:
		if home != null:
			home.use_aimed = false
		_aim({})
		return
	if not _seat_uid.is_empty():
		var walk := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if walk.length() > WALK_OFF and not MouseCapture.blocked(get_tree()):
			_stand_up(av, true)
		else:
			av.global_position = _seat_at
			_aim({})
			_verb = "Aufstehen"
			return
	home.use_aimed = false
	var other := home.at_door(av.position) or home.garage_aimed
	var t := {} if other else nearest(av.global_position, av.yaw)
	if not t.is_empty() and home.at_editor_trigger(av.position, av.yaw):
		# The editor trigger only wins when it is nearer than the piece (the wall TV itself).
		var trg := home.room().to_global(home.furnishing.trigger_local_pos(home.room()))
		var to_trg := Vector2(trg.x - av.position.x, trg.z - av.position.z).length()
		var node := t["node"] as Node3D
		var edge := HomeUseAim.edge_distance(
			av.global_position, node, HomeUseAim.footprint(str(t["teil"]))
		)
		if edge + 0.05 < to_trg:
			home.use_aimed = true
		else:
			t = {}
	_aim(t)


## Takes [param t] as the target: prompt verb and floor ring follow it.
func _aim(t: Dictionary) -> void:
	target = t
	_verb = action_text(t)
	var node := t.get("node") as Node3D
	HomeUseAim.show_marker(_marker, node, HomeUseAim.footprint(str(t.get("teil", ""))))


func _unhandled_input(event: InputEvent) -> void:
	if home == null or editor.active or not event.is_action_pressed("interact"):
		return
	if _seat_uid.is_empty() and (target.is_empty() or _verb == "Besetzt"):
		return
	get_viewport().set_input_as_handled()
	use_requested.emit(_seat_uid if not _seat_uid.is_empty() else str(target["uid"]))


## The usable piece meant from [param at] (global) facing [param yaw]: the nearest footprint
## edge within [constant REACH], pieces in front preferred. `{uid, teil, nutzung, node}`.
func nearest(at: Vector3, yaw: float = NAN) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	var usage := HomeUseDesk.usage()
	for uid: String in home.furnishing.piece_nodes:
		var node := home.furnishing.piece_nodes[uid] as Node3D
		if node == null or not is_instance_valid(node):
			continue
		var piece: Dictionary = node.get_meta("piece", {})
		var use := str(usage.get(str(piece.get("teil", "")), ""))
		if not ACTIONS.has(use):
			continue
		var score := HomeUseAim.score(at, yaw, node, HomeUseAim.footprint(str(piece["teil"])))
		if score < REACH and score < best_score:
			best_score = score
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
		"herd":
			return "Herd aus" if on else "Herd an"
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
		_stand_up(av, false)


## Off the seat: the figure stands in front of the piece; [param tell] asks the server too.
func _stand_up(av: AvatarController, tell: bool) -> void:
	var uid := _seat_uid
	_seat_uid = ""
	if av != null:
		HomeUseLook.pose(av.body, "", null)
		var node := home.furnishing.piece_nodes.get(uid) as Node3D
		if node != null and is_instance_valid(node):
			av.global_position = HomeUseLook.stand_point(node)
	if tell:
		use_requested.emit(uid)


## Esc / pad B while seated: stands up like F ([EscapeChain]).
func escape_close() -> bool:
	if _seat_uid.is_empty():
		return false
	_stand_up(avatar_source.call(), true)
	return true
