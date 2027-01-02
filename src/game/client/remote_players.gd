class_name RemotePlayers
extends Node3D
## Shows the other players from the `mitspieler` message in the world.

## The display lags this far behind so reports can be interpolated.
const DELAY := 0.15

## At most this many profiles are kept (a session holds fewer players).
const MAX_PROFILES := 64

## Ground height of figures on foot: indoors the own floor (other players only exist
## in the same place), set by [InteriorGame].
var ground_y := 0.0
## The subway; null without.
var metro: MetroWorld = null
## Concert arenas: their floors lie on several levels.
var halls: Array[ArenaHall] = []
var _figures: Dictionary[String, RemotePlayer] = {}
## Profile per ID, even before the figure is visible.
var _profiles: Dictionary[String, Dictionary] = {}
## Phone per ID while it is out.
var _phones: Dictionary[String, Dictionary] = {}
## Player id -> car build plan ([TuningRules]).
var _cars: Dictionary[String, Dictionary] = {}


## Takes over the list: entries {id, name, x, z, yaw, modus}. Missing ones disappear.
func show_players(list: Array) -> void:
	var now := _now()
	var seen: Dictionary[String, bool] = {}
	for raw: Variant in list:
		var entry := clean(raw)
		if entry.is_empty():
			continue
		var id: String = entry["id"]
		seen[id] = true
		if not _figures.has(id):
			var figure := RemotePlayer.new()
			figure.setup(id, entry["name"], _profiles.get(id, {}))
			figure.car_plan = _cars.get(id, {})
			figure.phone = _phones.get(id, {})
			_figures[id] = figure
			add_child(figure)
		if _figures[id].mode != int(entry["mode"]):
			_figures[id].buffer.clear()
		_figures[id].mode = entry["mode"]
		_figures[id].taken = entry["taken"]
		_figures[id].water.report(entry["posture"], entry["height"])
		_figures[id].report(now, entry, metro)
		_figures[id].hop.report(entry["jumps"])
	for id: String in _figures.keys():
		if not seen.has(id):
			_figures[id].queue_free()
			_figures.erase(id)


## Remembers another player's figure and redresses a visible one right away.
func set_profile(player_id: String, _name: String, avatar: Dictionary) -> void:
	var data := AvatarCheck.clean(avatar)
	if data.is_empty():
		return
	if not _profiles.has(player_id) and _profiles.size() >= MAX_PROFILES:
		_profiles.erase(_profiles.keys()[0])
	_profiles[player_id] = data
	if _figures.has(player_id):
		_figures[player_id].show_profile(data)


## Remembers another player's car build and shows it on a visible car right away.
func set_car(player_id: String, plan: Dictionary) -> void:
	if plan.is_empty():
		_cars.erase(player_id)
	elif _cars.has(player_id) or _cars.size() < MAX_PROFILES:
		_cars[player_id] = TuningRules.sanitize(plan)
	if _figures.has(player_id):
		_figures[player_id].car_plan = _cars.get(player_id, {})


## Remembers whether another player has the phone out ({} = put away).
func set_phone(player_id: String, look: Dictionary) -> void:
	if look.is_empty():
		_phones.erase(player_id)
	elif _phones.has(player_id) or _phones.size() < MAX_PROFILES:
		_phones[player_id] = look
	if _figures.has(player_id):
		_figures[player_id].phone = look


## Known profile for [param player_id]; {} if none.
func profile(player_id: String) -> Dictionary:
	return _profiles.get(player_id, {})


## The figure for [param player_id]; null if it isn't visible.
func figure(player_id: String) -> RemotePlayer:
	return _figures.get(player_id)


## Where the other players walk right now (world); drivers and hidden figures left out.
func walkers() -> PackedVector3Array:
	var out := PackedVector3Array()
	for figure_node: RemotePlayer in _figures.values():
		if figure_node.visible and figure_node.body != null and figure_node.body.visible:
			out.append(figure_node.global_position)
	return out


func count() -> int:
	return _figures.size()


## Validated entry {id, name, pos, yaw, mode, taken, …}; {} if it is unusable.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	if not d.get("id") is String or not d.get("name") is String:
		return {}
	var spot := ServerSections.spot(d)
	if spot.is_empty() or str(d["id"]).is_empty():
		return {}
	return {
		"id": str(d["id"]).left(ServerCore.MAX_ID_LENGTH),
		"name": str(d["name"]).left(PlayerName.MAX_LENGTH),
		"pos": Vector2(spot["x"], spot["z"]),
		"yaw": spot["yaw"],
		"mode": spot["modus"],
		"place": spot.get("ort", {}),
		"taken": TakenCar.clean(d.get("wagen")),
		"posture": clampi(int(d.get("haltung", -1)), -1, AvatarSwim.Posture.HEADER),
		"jumps": posmod(int(d.get(JumpRules.FLAG, 0)), JumpRules.ROUND),
		"height": float(d["hoehe"]) if d.get("hoehe") is float or d.get("hoehe") is int else NAN,
	}


func _process(delta: float) -> void:
	var time := _now() - DELAY
	var road := _road()
	for figure_node: RemotePlayer in _figures.values():
		if metro != null and MetroPlace.is_metro(figure_node.place):
			figure_node.advance_below(time, delta, metro)
		else:
			figure_node.advance(time, delta, road, _ground_of(figure_node))


func _ground_of(figure: RemotePlayer) -> float:
	var hall := ArenaHall.at(halls, figure.position)
	var y := NAN if hall == null else hall.floor_under(figure.position)
	return ground_y if is_nan(y) else y


## The city's roadway next to this node; null without a city (everything flat).
func _road() -> RoadHeight:
	var parent := get_parent()
	var life := null if parent == null else parent.get_node_or_null("CityLife") as CityLife
	return null if life == null else life.road


static func _now() -> float:
	return Time.get_ticks_usec() / 1.0e6
