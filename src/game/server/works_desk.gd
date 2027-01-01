class_name WorksDesk
extends RefCounted
## Server counter of the machinery in the works: hoists, gate barriers and machines are the
## same for all players. The rules are in Rust (`WorksNative`, `works/`); nothing of it is saved.

const ERR_WORKS := "werk"
const META := &"werkanlagen"
const COUNT := &"werkanlagen_zahl"
const WEATHER_AT := &"werkanlagen_wetter"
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
	place_raw(core, ParkingGround.on_map(known, CityBuildings.PLAN).map(WorksState.entry))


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
	var refused := _do(native, msg, Vector3(player.position.x, player.height, player.position.y))
	if not refused.is_empty():
		return [GameMessage.error(ERR_WORKS, refused, msg)]
	var out := WorksMessage.state(player.id, _view(native))
	out["anfrage_id"] = msg["anfrage_id"]
	return [out]


## Rides or works what [param msg] of somebody at [param at] asks for; "" or why not.
static func _do(native: RefCounted, msg: Dictionary, at: Vector3) -> String:
	var site := str(msg.get("anlage", ""))
	var device := str(msg.get("geraet", ""))
	if site.length() > MAX_ID or device.length() > MAX_ID:
		return "Das gibt es hier nicht"
	match str(msg["typ"]):
		WorksMessage.AUFZUG_RUFEN:
			return native.call(&"call_lift", site, int(msg["halt"]), at)
		WorksMessage.GERAET_BEDIENEN:
			return native.call(&"work", site, device, at)
	return ""


## The machines of the works [param site]: {name: [from, to, seconds since]}.
static func devices(core: ServerCore, site: String) -> Dictionary:
	var native := _native(core)
	if native != null:
		for s: Dictionary in _view(native):
			if str(s["id"]) == site:
				return s.get("geraete", {})
	return {}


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
	_tell_weather(core, native)
	native.call(&"tick", delta, cars, walkers)
	if native.call(&"take_changed"):
		var view := _view(native)
		for p: PlayerRecord in core.online():
			out.append(WorksMessage.state(p.id, view))
	return out


## The wind turbines need the wind; once a second is enough.
static func _tell_weather(core: ServerCore, native: RefCounted) -> void:
	var second := int(core.clock.seconds)
	if int(core.get_meta(WEATHER_AT, -1)) != second:
		core.set_meta(WEATHER_AT, second)
		native.call(&"weather", float(core.clock.weather_now()["wind"]), core.clock.seconds)


static func _view(native: RefCounted) -> Array:
	var data: Variant = JSON.parse_string(str(native.call(&"view")))
	return data if data is Array else []
