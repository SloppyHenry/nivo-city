class_name BoatDesk
extends RefCounted
## The server's boats: berths of the map ([BoatBerths]), who drives which one, whether a
## reported boat is on water, and the way home for abandoned ones. Rules in Rust
## ([code]FleetNative[/code]); called by [ServerCore] and [MobilDesk].

const NATIVE := &"FleetNative"
const ERR_BOAT := "boot"
const NOT_YOURS_TEXT := "Du fährst kein Boot"
const ON_FOOT_TEXT := "Ins Boot geht es nur zu Fuß"
const _BOAT := PlayerModeSwitch.Mode.BOOT
## Abandoned boats are looked after this often (s).
const LOOK_EVERY := 1.0
## Reports on foot right after boarding may still be on their way (s).
const LATE := 3.0

var _fleet: RefCounted = null
var _time := 0.0
var _wait := 0.0
## Players that asked for the boats, and whether something changed since the last `boote`.
var _asked: Dictionary[String, bool] = {}
var _changed := false
## Player id -> time of boarding.
var _since: Dictionary[String, float] = {}


## Boats at the berths of [param map] in the city [param life]; all lie at home again.
static func share(core: ServerCore, map: MapData, life: CityLife) -> void:
	if life == null:
		return
	WaterQuery.use_field(ground_of(map, life.road.terrain()))
	var solids: RefCounted = null if life.solids == null else life.solids.native()
	core.boats.moor(BoatBerths.of(map, solids))


## Ground for the water of [param map]: [param drawn], or decoded from the map where the streets
## are flat (dedicated server), so that it knows the same water as the players.
static func ground_of(map: MapData, drawn: GroundHeight) -> HeightField:
	var f := drawn as HeightField
	if f != null or map == null or map.terrain.is_empty():
		return f
	return TerrainCodec.decode(map.terrain)


## Boats at [param berths] (x, z, yaw); everyone aboard is on foot afterwards.
func moor(berths: PackedVector3Array) -> void:
	_fleet = null
	_changed = true
	if berths.is_empty() or not ClassDB.class_exists(NATIVE):
		return
	_fleet = ClassDB.instantiate(NATIVE) as RefCounted
	_fleet.call(&"moor", berths)


func count() -> int:
	return 0 if _fleet == null else int(_fleet.call(&"count"))


## Pose (x, z, yaw) of boat [param nr].
func pose(nr: int) -> Vector3:
	return _fleet.call(&"pose", nr)


## Number of the boat [param player_id] drives, -1 = none.
func driven_by(player_id: String) -> int:
	return -1 if _fleet == null else int(_fleet.call(&"driven_by", player_id))


## `boote_holen` and `boot_einsteigen`.
func answer(msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if str(msg["typ"]) == BoatMessage.BOARD:
		var no := _board(player, int(msg["nr"]))
		if not no.is_empty():
			return [GameMessage.error(ERR_BOAT, no, msg)]
	_asked[player.id] = true
	return [BoatMessage.list(player.id, list())]


func _board(player: PlayerRecord, nr: int) -> String:
	if _fleet == null:
		return LifeDesk.UNAVAILABLE_TEXT
	if player.mode != PlayerModeSwitch.Mode.FUSS or not player.place.is_empty():
		return ON_FOOT_TEXT
	var no := str(_fleet.call(&"board", player.id, nr, player.position))
	if no.is_empty():
		_since[player.id] = _time
		_changed = true
	return no


## Why [param player] may not be at [param pos] in [param mode]; "" if nothing is against it.
func refusal(player: PlayerRecord, msg: Dictionary, pos: Vector2, mode: int, now: float) -> String:
	var no := MetroRules.refusal(player, msg, pos, mode, now)
	if not no.is_empty() or mode != _BOAT:
		return no
	if driven_by(player.id) < 0:
		_ashore(player)
		return NOT_YOURS_TEXT
	return str(_fleet.call(&"check", WaterQuery.native(), player.id, pos, float(msg["yaw"])))


## After an accepted position: the boat goes along, or its driver got out.
func moved(player: PlayerRecord) -> void:
	if driven_by(player.id) < 0:
		return
	if player.mode == _BOAT:
		_fleet.call(&"put", player.id, player.position, player.yaw)
	elif player.last_mode == _BOAT or _time - _since.get(player.id, 0.0) > LATE:
		leave(player)


## [param player] got out or lost the connection: the boat stays where it is.
func leave(player: PlayerRecord) -> void:
	_ashore(player)
	_since.erase(player.id)
	if not player.connected:
		_asked.erase(player.id)
	if _fleet != null and _fleet.call(&"leave", player.id, _time):
		_changed = true


## Changed boats for everyone in [param present] who asked.
func tick(delta: float, present: Array[PlayerRecord]) -> Array[Dictionary]:
	_time += delta
	_wait -= delta
	if _fleet != null and _wait <= 0.0:
		_wait = LOOK_EVERY
		var people := PackedVector2Array()
		for p: PlayerRecord in present:
			if p.has_position:
				people.append(p.position)
		_changed = _fleet.call(&"tick", _time, people) or _changed
	var out: Array[Dictionary] = []
	if not _changed:
		return out
	_changed = false
	var boats := list()
	for p: PlayerRecord in present:
		if _asked.has(p.id):
			out.append(BoatMessage.list(p.id, boats))
	return out


## All boats as `boote` carries them.
func list() -> Array:
	var out: Array = []
	for nr: int in count():
		var at := pose(nr)
		var entry := {
			"nr": nr,
			"x": snappedf(at.x, 0.01),
			"z": snappedf(at.y, 0.01),
			"yaw": snappedf(at.z, 0.001),
			"fahrer": str(_fleet.call(&"driver", nr)),
		}
		out.append(entry)
	return out


static func _ashore(player: PlayerRecord) -> void:
	if player.mode == _BOAT:
		player.mode = PlayerModeSwitch.Mode.FUSS
