class_name HomeUseChoice
extends RefCounted
## Which of the options ([HomeUsePick]) at a piece of furniture is meant. The view chooses, seen
## from the point it turns around (in first person the eyes), so the control in the middle of
## the screen wins. Controls lying close together (oven and its door) the view can't tell apart:
## [method step] goes on to the next one, which stays until the player looks elsewhere.

const ACTION := &"next_control"
## Option of a mirror nearby: changing the look stays with [InteriorGame], F is left to it.
const LOOK := "aussehen"
const LOOK_TEXT := "Aussehen ändern"
## The piece's own use and the mirror count as this much nearer to the middle of the view (rad).
const MAIN_BIAS := 0.03
## Turning the view by this much (rad) gives up a control chosen by [method step].
const LET_GO := 0.35

var _all: Array = []
var _now := -1
var _uid := ""
var _ahead := Vector3.ZERO
## Control chosen by [method step], null while the view chooses.
var _held: Variant = null


## The option of [param all] at piece [param uid] meant when looking along [param ahead] from
## [param from]; {} without options.
func pick(all: Array, uid: String, from: Vector3, ahead: Vector3) -> Dictionary:
	if uid != _uid or (_held != null and ahead.angle_to(_ahead) > LET_GO):
		_held = null
	_uid = uid
	_all = all
	if _held == null:
		_ahead = ahead
	_now = _index_of(_held) if _held != null else -1
	if _now < 0:
		_held = null
		_now = nearest(all, from, ahead)
	return all[_now] if _now >= 0 else {}


## Goes on to the next option; false if there is no other.
func step() -> bool:
	if _all.size() < 2:
		return false
	_now = (_now + 1) % _all.size()
	_held = str(_all[_now]["teil"])
	return true


## What [method step] would choose, "" without another option.
func next_text() -> String:
	return "" if _all.size() < 2 else "Weiter: " + str(_all[(_now + 1) % _all.size()]["text"])


## The prompt for [method step], a line below the one for F.
func prompt() -> ActionPrompt:
	var out := ActionPrompt.use_key("MoebelWeiter", next_text)
	out.keys = "R"
	out.pad_key = "R3"
	out.action = ACTION
	return out


## The option of [param mirror] beside a piece.
static func look_at_mirror(mirror: HomeMirror) -> Dictionary:
	return {"teil": LOOK, "text": LOOK_TEXT, "at": mirror.global_position}


func _index_of(teil: Variant) -> int:
	for i: int in _all.size():
		if str(_all[i]["teil"]) == str(teil):
			return i
	return -1


## Index of the option nearest to the middle of the view, -1 without options.
static func nearest(all: Array, from: Vector3, ahead: Vector3) -> int:
	var best := -1
	var best_a := INF
	for i: int in all.size():
		var o: Dictionary = all[i]
		var angle := ahead.angle_to((o["at"] as Vector3) - from)
		if str(o["teil"]) in ["", LOOK]:
			angle -= MAIN_BIAS
		if angle < best_a:
			best_a = angle
			best = i
	return best


## Point the view of figure [param av] turns around: its eyes or the pivot of the camera.
static func view_from(av: AvatarController) -> Vector3:
	if av.camera.first_person:
		return av.camera.global_position
	return av.global_position + Vector3.UP * OrbitCamera.PIVOT_HEIGHT
