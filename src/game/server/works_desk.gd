class_name WorksDesk
extends RefCounted
## Server counter of the machinery in the works: hoists and gate barriers are the same for all
## players. The rules are in Rust (`WorksNative`, `works/`); nothing of it is saved.

const ERR_WORKS := "werk"
const META := &"werkanlagen"
const COUNT := &"werkanlagen_zahl"
const MAX_ID := 120
const _AUTO := PlayerModeSwitch.Mode.AUTO
const _WALK := PlayerModeSwitch.Mode.FUSS


static func handles(type: String) -> bool:
	return type in WorksMessage.REQUESTS


## Takes over the machinery among [param placements].
static func share(core: ServerCore, placements: Array[GlbPlacement]) -> void:
	var known: Array[GlbPlacement] = []
	for p: GlbPlacement in placements:
		if WorksState.known(WorksState.key_of(p)):
			known.append(p)
	place_raw(core, ParkingGround.lifted(known, CityBuildings.PLAN).map(WorksState.entry))


## Like [method share] with ready entries ([method WorksState.entry]).
static func place_raw(core: ServerCore, list: Array) -> void:
	if not ClassDB.class_exists(WorksState.NATIVE):
		return
	var native: RefCounted = _native(core)
	if native == null:
		native = ClassDB.instantiate(WorksState.NATIVE)
		core.set_meta(META, native)
	core.set_meta(COUNT, native.call(&"set_sites", JSON.stringify(list)))


static func _native(core: ServerCore) -> RefCounted:
	return core.get_meta(META) if core.has_meta(META) else null


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var native: RefCounted = _native(core)
	if native == null and str(msg["typ"]) == WorksMessage.WERK_HOLEN:
		# The map is not planned yet; the state follows as soon as it is.
		var none := WorksMessage.state(player.id, [])
		none["anfrage_id"] = msg["anfrage_id"]
		return [none]
	if native == null:
		return [GameMessage.error(ERR_WORKS, LifeDesk.UNAVAILABLE_TEXT, msg)]
	if str(msg["typ"]) == WorksMessage.AUFZUG_RUFEN:
		var site := str(msg["anlage"])
		if site.length() > MAX_ID:
			return [GameMessage.error(ERR_WORKS, "Diesen Aufzug gibt es nicht", msg)]
		var at := Vector3(player.position.x, player.height, player.position.y)
		var refused: String = native.call(&"call_lift", site, int(msg["halt"]), at)
		if not refused.is_empty():
			return [GameMessage.error(ERR_WORKS, refused, msg)]
	var out := WorksMessage.state(player.id, _view(native))
	out["anfrage_id"] = msg["anfrage_id"]
	return [out]


static func tick(core: ServerCore, delta: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if int(core.get_meta(COUNT, 0)) == 0:
		return out
	var native: RefCounted = core.get_meta(META)
	var cars := PackedVector3Array()
	var walkers := PackedVector3Array()
	for p: PlayerRecord in core.online():
		if p.has_position and p.mode == _AUTO:
			var y := p.drive_y if is_finite(p.drive_y) else p.height
			cars.append(Vector3(p.position.x, y, p.position.y))
		elif p.has_position and p.mode == _WALK:
			walkers.append(Vector3(p.position.x, p.height, p.position.y))
	native.call(&"tick", delta, cars, walkers)
	if native.call(&"take_changed"):
		var view := _view(native)
		for p: PlayerRecord in core.online():
			out.append(WorksMessage.state(p.id, view))
	return out


static func _view(native: RefCounted) -> Array:
	var data: Variant = JSON.parse_string(str(native.call(&"view")))
	return data if data is Array else []
