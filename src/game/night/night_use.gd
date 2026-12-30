class_name NightUse
extends Node
## Taking part in a pub or club: sit down, dance, play pool or darts (F / pad X), and the
## drink after buying one. The server gives out the stands ([NightDesk]); its answer moves
## the own figure and those of the others. Walking off or Esc ends it.

const REACH := 1.0
const MAX_DY := 1.3
## Most that [method NightVenues.Venue.slack] gives (m).
const MAX_SLACK := 0.6
const SOFA_SLACK := 0.4
const WALK_OFF := 0.25
const VERBS: Dictionary = {
	"liege": "Hinlegen",
	"tanzflaeche": "Tanzen",
	"billard_stoss": "Billard spielen",
	"dart": "Dart spielen",
	"dj": "Auflegen",
	"lichtpult": "Licht steuern",
	"tonpult": "Ton mischen",
}
const INSTRUMENT_VERBS: Dictionary = {
	InstrumentTones.ORGAN: "Orgel spielen", InstrumentTones.PIANO: "Klavier spielen"
}

## The own figure has taken its place at [param at] (world).
signal placed(at: Vector3)

var venues: NightVenues
var life: NightLife
var client: GameClient
var modes: PlayerModeSwitch
var others: RemotePlayers
var prompt: ActionPrompt
## Shop counter in reach: distance to it, INF without one.
var counter_far: Callable = func() -> float: return INF
## Whether the player is in a flat of their own or on a visit: the furniture of the house around
## it is not there then.
var elsewhere: Callable = func() -> bool: return false
var _venue: NightVenues.Venue
var _stand := -1
var _far := INF
var _verb := ""
var _poses: Dictionary[String, NightPose] = {}
## Where the own figure stood before it took its stand.
var _came_from := Vector3.INF


func _init() -> void:
	prompt = ActionPrompt.use_key("NachtHinweis", func() -> String: return _verb)
	add_to_group(EscapeChain.GROUP)


## Whether the use key belongs to a stand here and not to the counter next to it.
func wants_key() -> bool:
	return _stand >= 0 and not is_seated() and _far < float(counter_far.call())


func is_seated() -> bool:
	return _poses.has(client.state.player_id) and _poses[client.state.player_id].stand >= 0


## The instrument the player sits at: {instrument, haus ([NightVenues.Venue]), platz}, else {}.
func instrument_seat() -> Dictionary:
	if not is_seated() or not sits_at_instrument(client.state.player_id):
		return {}
	var pose := _poses[client.state.player_id]
	var kind := str(pose.venue.stands[pose.stand]["instrument"])
	return {"instrument": kind, "haus": pose.venue, "platz": pose.stand}


func sits_at_instrument(who: String) -> bool:
	var pose: NightPose = _poses.get(who)
	if pose == null or pose.stand < 0:
		return false
	return not str(pose.venue.stands[pose.stand].get("instrument", "")).is_empty()


## Hands of [param who] on the keys, or in the lap.
func set_playing(who: String, on: bool) -> void:
	if _poses.has(who):
		_poses[who].playing = on


## The stand the player has: {haus, platz, art}; {} without one.
func own_stand() -> Dictionary:
	if not is_seated():
		return {}
	var pose := _poses[client.state.player_id]
	var art := str(pose.venue.stands[pose.stand]["art"])
	return {"haus": pose.venue.id, "platz": pose.stand, "art": art}


func _physics_process(_delta: float) -> void:
	_verb = ""
	_stand = -1
	var av := _avatar()
	if av == null or MouseCapture.blocked(get_tree()):
		return
	if is_seated():
		_hold(av)
		return
	_aim(av.global_position)
	if wants_key():
		var there: Dictionary = _venue.stands[_stand]
		var plain := str(VERBS.get(str(there["art"]), "Hinsetzen"))
		_verb = str(INSTRUMENT_VERBS.get(str(there.get("instrument", "")), plain))


func _process(_delta: float) -> void:
	var now: float = life.clock.call()
	for who: String in _poses.keys():
		var pose := _poses[who]
		if not is_instance_valid(pose.body) or now > pose.until:
			_end(who)
		else:
			pose.update(now)


func _unhandled_input(event: InputEvent) -> void:
	if _verb.is_empty() or not event.is_action_pressed("interact"):
		return
	get_viewport().set_input_as_handled()
	if is_seated():
		_leave()
	else:
		_ask(_venue.id, _stand)


## Esc / pad B at a stand: leaves it ([EscapeChain]).
func escape_close() -> bool:
	if not is_seated():
		return false
	_leave()
	return true


## The server's `nacht_stand` ([NightMessage]).
func take(msg: Dictionary) -> void:
	if str(msg.get("typ", "")) != NightMessage.NACHT_STAND:
		return
	life.taken = msg["belegt"]
	var there := {}
	for house: String in life.taken:
		var v := venues.venue(house)
		for key: String in life.taken[house]:
			var who := str(life.taken[house][key])
			if v != null and int(key) < v.stands.size():
				there[who] = true
				_place(who, v, int(key))
	for who: String in _poses.keys():
		if _poses[who].stand >= 0 and not there.has(who):
			_end(who)
	var drinker := str(msg["trinkt"])
	if not drinker.is_empty():
		_drink(drinker, str(msg["was"]))


## The stand meant from [param at]: near, free, for guests, and nobody there.
func _aim(at: Vector3) -> void:
	_far = REACH
	for v: NightVenues.Venue in venues.near(Vector2(at.x, at.z), REACH + MAX_SLACK):
		var close := _in_reach(v, at)
		if close.is_empty():
			continue
		var busy := {}
		for i: int in life.taken_in(v):
			busy[i] = true
		var guests := life.people(v)
		for k: int in range(0, guests.size(), 4):
			busy[int(guests[k])] = true
		var shut := v.open(life.hours.call()) <= 0.0
		for i: int in close:
			var desk := StageDesk.reach(str(v.stands[i]["art"])) > 0
			if busy.has(i) and (not desk or life.taken_in(v).has(i)):
				continue
			if shut and (desk or str(v.stands[i]["art"]) == NightDesk.DANCE):
				continue
			if close[i] < _far:
				_far = close[i]
				_venue = v
				_stand = i


## The stands of [param v] for guests within [constant REACH] of [param at]: {stand: distance}.
func _in_reach(v: NightVenues.Venue, at: Vector3) -> Dictionary[int, float]:
	var out: Dictionary[int, float] = {}
	var away := bool(elsewhere.call())
	var here := v.current_xf().affine_inverse() * at
	for i: int in v.around(here):
		if away and v.in_flat(i):
			continue
		var p: Vector3 = v.stands[i]["pos"]
		var far := Vector2(p.x - here.x, p.z - here.z).length() - v.slack(i)
		if far < REACH and absf(p.y - here.y) < MAX_DY and bool(v.stands[i]["frei"]):
			out[i] = far
	return out


## At the stand: stays there until the player walks off.
func _hold(av: AvatarController) -> void:
	var walk := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if walk.length() > WALK_OFF:
		_leave()
		return
	var pose := _poses[client.state.player_id]
	var p := pose.venue.spot(pose.stand)
	av.position = Vector3(p.x, av.position.y, p.z)
	if float(counter_far.call()) == INF:
		var art := str(pose.venue.stands[pose.stand]["art"])
		_verb = "Aufhören" if VERBS.has(art) and art != BuildingPlaces.BED else "Aufstehen"


func _leave() -> void:
	var pose := _poses[client.state.player_id]
	_ask(pose.venue.id, -1)
	_end(client.state.player_id)


func _ask(house: String, stand: int) -> void:
	client.request(
		func(id: int, me: String) -> Dictionary: return NightMessage.use(id, me, house, stand)
	)


func _place(who: String, v: NightVenues.Venue, stand: int) -> void:
	var old: NightPose = _poses.get(who)
	var body := _body(who)
	if body == null or old != null and old.venue == v and old.stand == stand:
		return
	if who == client.state.player_id:
		var av := _avatar()
		_came_from = av.position
		av.yaw = v.yaw(stand)
	_end(who, false)
	var pose := NightPose.new()
	pose.body = body
	pose.venue = v
	pose.stand = stand
	_poses[who] = pose
	if who == client.state.player_id and stand >= 0:
		placed.emit(v.spot(stand))


func _drink(who: String, ware: String) -> void:
	var body := _body(who)
	if body == null:
		return
	if not _poses.has(who):
		_poses[who] = NightPose.new()
		_poses[who].body = body
	_poses[who].sip(ware, life.clock.call())


## Ends what [param who] does; the own figure goes back [param home] to where it came from.
func _end(who: String, home := true) -> void:
	var pose: NightPose = _poses.get(who)
	if pose == null:
		return
	_poses.erase(who)
	pose.release()
	var av := _avatar()
	if home and pose.stand >= 0 and who == client.state.player_id and av != null:
		av.place(Vector2(_came_from.x, _came_from.z), av.yaw)


func _avatar() -> AvatarController:
	var av := modes.avatar if modes != null else null
	return av if av != null and av.is_inside_tree() and av.visible else null


func _body(who: String) -> Avatar:
	if who == client.state.player_id:
		return _avatar().body if _avatar() != null else null
	var figure := others.figure(who) if others != null else null
	return figure.body if figure != null else null
