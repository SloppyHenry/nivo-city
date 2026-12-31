class_name RidesDesk
extends RefCounted
## Server counter of the rides: they turn the same for all players. The rules are in Rust
## (`RidesNative`, `rides/`); nothing of it is saved.

const ERR_RIDE := "fahrt"
const META := &"fahrgeschaefte"
const COUNT := &"fahrgeschaefte_zahl"
const AGAIN := &"fahrgeschaefte_wieder"
const MAX_ID := 120
## Everyone hears of all rides at least this often (s), so that nobody drifts apart.
const AGAIN_S := 20.0
const SITES := &"fahrgeschaefte_orte"
## Within this distance on the map (m) the height of a figure counts: rim and plaza.
const NEAR := 75.0
const _WALK := PlayerModeSwitch.Mode.FUSS


static func handles(type: String) -> bool:
	return type in RideMessage.REQUESTS


## Takes over the rides among [param placements].
static func share(core: ServerCore, placements: Array[GlbPlacement]) -> void:
	var known: Array[GlbPlacement] = []
	for p: GlbPlacement in placements:
		if RideModel.known(RideModel.key_of(p)):
			known.append(p)
	place_raw(core, ParkingGround.lifted(known, CityBuildings.PLAN).map(WorksState.entry))


## Like [method share] with ready entries ([method WorksState.entry]).
static func place_raw(core: ServerCore, list: Array) -> void:
	if not ClassDB.class_exists(RideModel.NATIVE):
		return
	var native := _native(core)
	if native == null:
		native = ClassDB.instantiate(RideModel.NATIVE)
		core.set_meta(META, native)
	var places := PackedVector2Array()
	for e: Dictionary in list:
		places.append(Vector2(float(e["o"][0]), float(e["o"][2])))
	core.set_meta(SITES, places)
	core.set_meta(COUNT, native.call(&"set_sites", JSON.stringify(list)))


static func _native(core: ServerCore) -> RefCounted:
	return core.get_meta(META) if core.has_meta(META) else null


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var native := _native(core)
	if str(msg["typ"]) == RideMessage.FAHRT_BEDIENEN:
		var refused := _work(native, msg, player)
		if not refused.is_empty():
			return [GameMessage.error(ERR_RIDE, refused, msg)]
	var out := RideMessage.state(player.id, _view(native))
	out["anfrage_id"] = msg["anfrage_id"]
	return [out]


## Works what [param msg] of [param player] asks for; "" or why not.
static func _work(native: RefCounted, msg: Dictionary, player: PlayerRecord) -> String:
	var site := str(msg.get("anlage", ""))
	var key := str(msg.get("schalter", ""))
	if native == null or site.length() > MAX_ID or key.length() > MAX_ID:
		return "Das gibt es hier nicht"
	var at := Vector3(player.position.x, player.height, player.position.y)
	return native.call(&"work", site, key, at)


static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if int(core.get_meta(COUNT, 0)) == 0:
		return out
	var native := _native(core)
	var walkers := PackedVector3Array()
	var places: PackedVector2Array = core.get_meta(SITES)
	for p: PlayerRecord in core.online():
		p.by_ride = p.has_position and _near(places, p.position)
		if p.by_ride and p.mode == _WALK and is_finite(p.height):
			walkers.append(Vector3(p.position.x, p.height, p.position.y))
	native.call(&"tick", delta, walkers)
	var again := float(core.get_meta(AGAIN, 0.0)) + delta
	if native.call(&"take_changed") or again >= AGAIN_S:
		again = 0.0
		var view := _view(native)
		for p: PlayerRecord in core.online():
			out.append(RideMessage.state(p.id, view))
	core.set_meta(AGAIN, again)
	return out


static func _near(places: PackedVector2Array, at: Vector2) -> bool:
	for place: Vector2 in places:
		if place.distance_to(at) < NEAR:
			return true
	return false


static func _view(native: RefCounted) -> Array:
	if native == null:
		return []
	var data: Variant = JSON.parse_string(str(native.call(&"view")))
	return data if data is Array else []
