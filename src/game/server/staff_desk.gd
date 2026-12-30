class_name StaffDesk
extends RefCounted
## Server counter for people at their work ([StaffPlan]): whoever stands next to one of them and
## asks ([ResidentMessage], `dienst:<building>#<number>`) gets an answer that fits the job and
## how the works are running. Nothing is stored.

const META := &"belegschaft"
const REACH := 4.5
const REACH_Y := 3.0
## A new answer comes after so long (s).
const NEXT_S := 3.0
const MAX_KEY := 120


## Takes over the buildings with staff among [param placements].
static func share(core: ServerCore, placements: Array[GlbPlacement]) -> void:
	var known: Array[GlbPlacement] = []
	for p: GlbPlacement in placements:
		var key := WorksState.key_of(p)
		if key == StaffMood.CONTROL or not StaffPlan.people(key).is_empty():
			known.append(p)
	place(core, ParkingGround.lifted(known, CityBuildings.PLAN))


## Like [method share] with buildings that are already on the ground.
static func place(core: ServerCore, known: Array) -> void:
	var controls := {}
	for p: GlbPlacement in known:
		if WorksState.key_of(p) == StaffMood.CONTROL:
			controls[WorksState.id_of(StaffMood.CONTROL, p.transform.origin)] = p.transform.origin
	var sites := {}
	for p: GlbPlacement in known:
		var key := WorksState.key_of(p)
		sites[WorksState.id_of(key, p.transform.origin)] = {
			"key": key,
			"xf": p.transform,
			"control": StaffMood.control_of(key, p.transform.origin, controls),
		}
	core.set_meta(META, sites)


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var key := str(msg["bewohner"])
	var who := StaffPlan.parse(key) if key.length() <= MAX_KEY else ["", -1]
	var sites: Dictionary = core.get_meta(META) if core.has_meta(META) else {}
	if player == null or not sites.has(who[0]):
		return [GameMessage.error(ResidentDesk.ERR, ResidentDesk.NOT_FOUND, msg)]
	var site: Dictionary = sites[who[0]]
	var index := int(who[1])
	if index < 0 or index >= StaffPlan.people(site["key"]).size():
		return [GameMessage.error(ResidentDesk.ERR, ResidentDesk.NOT_FOUND, msg)]
	var seconds: float = core.clock.seconds
	var mood := _mood(core, site, seconds)
	var at: Vector3 = (site["xf"] as Transform3D) * _pose(site, index, seconds, mood).at
	if not _near(player, at):
		return [GameMessage.error(ResidentDesk.ERR, ResidentDesk.TOO_FAR, msg)]
	var english := str(msg.get("sprache", "")) == "en"
	var turn := int(seconds / NEXT_S)
	var said := StaffPlan.answer(who[0], site["key"], index, mood.state, turn, english)
	return [
		{
			"typ": ResidentMessage.BEWOHNER_ANTWORT,
			"anfrage_id": int(msg["anfrage_id"]),
			"spieler_id": player.id,
			"bewohner": key,
			"name": "%s (%s)" % [said["name"], said["title"]],
			"tut": "",
			"beziehung": 0,
			"wort": "neutral",
			"neu": 0,
			"wunsch": str(said["text"]),
		}
	]


static func _pose(site: Dictionary, i: int, seconds: float, mood: StaffMood) -> StaffPlan.Pose:
	return StaffPlan.poses(site["key"], seconds, mood)[i]


static func _mood(core: ServerCore, site: Dictionary, seconds: float) -> StaffMood:
	var control := str(site["control"])
	if control.is_empty():
		return StaffMood.new()
	var machines := WorksDesk.devices(core, control)
	return StaffMood.at(
		seconds,
		func(name: String) -> Array:
			if machines.has(name):
				return [machines[name][1], machines[name][2]]
			return [2 if name == StaffMood.POWER else 0, INF]
	)


## Without a reported height the distance on the map has to do.
static func _near(player: PlayerRecord, at: Vector3) -> bool:
	if not player.has_position or player.position.distance_to(Vector2(at.x, at.z)) > REACH:
		return false
	return not is_finite(player.height) or absf(player.height - at.y) <= REACH_Y
