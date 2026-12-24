class_name TakenTraffic
extends RefCounted
## Cars of the server's traffic that players take over, by their number ([method
## TrafficFeed.car_id]; docs/multiplayer/TRAFFIC_SYNC.md). Who gets one and when it comes back
## is decided in Rust ([code]traffic_taken.rs[/code]); here only the nodes follow.

## Refusal of `auto_einsteigen`: the player has to get out again.
const ERR_GONE := "auto_weg"
const GONE_TEXT := "Das Auto hat schon jemand"
## Got in without saying which car: the number is what the server checks.
const UNKNOWN_TEXT := "Dieses Auto kennt der Server nicht"
const FAR_TEXT := "Das Auto ist schon weitergefahren"
const _TAKE := &"take"


static func _knows(t: VehicleTraffic) -> bool:
	return t != null and t.sim != null and t.sim.has_method(_TAKE)


## Server: the player at [param by] gets car [param number], which leaves the traffic of
## [param city]; otherwise the reason why not.
static func take(city: CityLife, number: int, by: Vector2) -> String:
	if not is_instance_valid(city) or not _knows(city.vehicles):
		return ""
	var t := city.vehicles
	var at := int(t.sim.call(_TAKE, number, by))
	if at < 0:
		var far := ClassDB.class_get_integer_constant(&"TrafficSimNative", &"TAKEN_TOO_FAR")
		return FAR_TEXT if at == far else GONE_TEXT
	t.remove_vehicle(t.vehicles[at])
	return ""


## Server: [param delta] s later players still have the cars [param held]; the others come back
## after a while, away from [param players].
static func rest(
	t: VehicleTraffic, delta: float, held: PackedInt64Array, players: PackedVector2Array
) -> void:
	if not _knows(t):
		return
	for number: int in t.sim.call(&"rest_taken", delta, held) as PackedInt64Array:
		restore(t, number, players)


## Car [param number] with its look into [param t] again; false if there is no room now, or if
## it is there already. On a guest the server says where it is.
static func restore(t: VehicleTraffic, number: int, players := PackedVector2Array()) -> bool:
	if not _knows(t) or not t.sim.call(&"bring_back", number, players):
		return false
	var old := t.get_node_or_null("Vehicle%d" % number)
	if old != null:  # left in this very frame and still has the name
		t.remove_child(old)
	var typ := VehicleModels.ai_type_for(number)
	var paint := VehicleParts.color_for(number)
	if number >= StationCars.first_id():
		paint = Color.WHITE
		for bay: Dictionary in t.sim.call(&"stations"):
			if int(bay["car"]) == number:
				typ = StringName(bay["vehicle"])
	var car := NativeTraffic.append(t, paint, number, typ)
	var gates := t.get_node_or_null(NodePath(StationCars.GATES)) as StationGates
	if gates != null:
		gates.car_back(number, car)
	return true


## Guest: car [param number] is not in the server's traffic, so nobody sees or touches it here.
static func drop(t: VehicleTraffic, number: int) -> void:
	var car := t.get_node_or_null("Vehicle%d" % number) as Vehicle
	if car != null and not car.is_queued_for_deletion():
		t.remove_vehicle(car)
