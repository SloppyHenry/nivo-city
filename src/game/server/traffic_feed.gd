class_name TrafficFeed
extends RefCounted
## The server computes cars and people (docs/multiplayer/TRAFFIC_SYNC.md): sends each guest
## who is outside the positions nearby ([constant INTERVAL]) and all cars
## ([constant FAR_EVERY]); reports the guests to the simulation as activity centres and
## obstacles.

const INTERVAL := 0.2
## Every n-th tick carries all cars (a far view needs them).
const FAR_EVERY := 5
const CAR_NEAR_M := 200.0
const PERSON_NEAR_M := 180.0

## Source of the simulation (the host's own world).
var life: CityLife
var _wait: float = 0.0
var _beat: int = 0


func _init(p_life: CityLife) -> void:
	life = p_life


## Due `verkehr` messages after [param delta] seconds for [param players].
func tick(delta: float, players: Array[PlayerRecord]) -> Array[Dictionary]:
	var guests := _guests(players)
	_steer(guests)
	_park(players)
	var out: Array[Dictionary] = []
	_wait -= delta
	if _wait > 0.0 or not is_instance_valid(life):
		return out
	_wait = maxf(_wait + INTERVAL, 0.0)
	_rest_taken(players)
	var far := _beat % FAR_EVERY == 0
	_beat += 1
	for p: PlayerRecord in guests:
		ServerProfil.begin("f.packen")
		var data := pack_for(p.position, far)
		out.append(GameMessage.traffic(p.id, TrafficCodec.to_text(data)))
		ServerProfil.end("f.packen")
	return out


## Positions around [param at] in the format of [TrafficCodec]; [param all] = all cars. If cars
## and people compute in Rust, Rust packs them directly from its state.
func pack_for(at: Vector2, all: bool) -> PackedByteArray:
	var sim: RefCounted = null if life.vehicles == null else life.vehicles.sim
	var crowd: RefCounted = null if life.citizens == null else life.citizens.crowd
	if sim == null or crowd == null:
		return TrafficCodec.pack(cars_near(at, all), people_near(at))
	var data := PackedByteArray([TrafficCodec.VERSION])
	data.append_array(sim.call(&"pack_near", at, CAR_NEAR_M, all))
	data.append_array(crowd.call(&"pack_near", at, PERSON_NEAR_M))
	data.append_array(crowd.call(&"pack_dogs", at, PERSON_NEAR_M))
	if sim.has_method(&"pack_taken"):
		data.append_array(sim.call(&"pack_taken"))
		if crowd.has_method(&"pack_heights"):
			data.append_array(crowd.call(&"pack_heights", at, PERSON_NEAR_M))
	return data


## Cars taken over that none of [param players] has any more come back ([TakenTraffic]).
func _rest_taken(players: Array[PlayerRecord]) -> void:
	var held := PackedInt64Array()
	var where := PackedVector2Array()
	for p: PlayerRecord in players:
		if not p.connected:
			continue
		where.append(p.position)
		for car: Dictionary in [p.taken_car, p.left_car]:
			if car.has(TakenCar.NUMBER):
				held.append(int(car[TakenCar.NUMBER]))
	TakenTraffic.rest(life.vehicles, INTERVAL, held, where)


## Cars around [param at]; [param all] = all.
func cars_near(at: Vector2, all: bool) -> Array:
	var out: Array = []
	if life.vehicles == null:
		return out
	for v: Vehicle in life.vehicles.vehicles:
		var p := v.position
		if all or at.distance_to(Vector2(p.x, p.z)) <= CAR_NEAR_M:
			out.append([TrafficFeed.car_id(v), p, v.rotation.y])
	return out


## Leute um [param at].
func people_near(at: Vector2) -> Array:
	var out: Array = []
	if life.citizens == null:
		return out
	var list := life.citizens.citizens
	for i: int in list.size():
		var c := list[i]
		var p := Vector2(c.position.x, c.position.z)
		if at.distance_to(p) <= PERSON_NEAR_M:
			out.append([i, p, c.rotation.y, c.mirror_flags()])
	return out


## ID of a car from the node name (`Vehicle<n>`, assigned when spawning).
static func car_id(v: Vehicle) -> int:
	return int(String(v.name).trim_prefix("Vehicle"))


static func _guests(players: Array[PlayerRecord]) -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	for p: PlayerRecord in players:
		if p.connected and p.has_position and p.place.is_empty():
			if p.id != GameMessage.LOCAL_PLAYER:
				out.append(p)
	return out


## Guests keep the figures around them awake; guests in a car are obstacles.
func _steer(guests: Array[PlayerRecord]) -> void:
	if not is_instance_valid(life):
		return
	var origins: Array[Vector3] = []
	var cars: Array[Vector2] = []
	for p: PlayerRecord in guests:
		origins.append(Vector3(p.position.x, 0.0, p.position.y))
		if p.mode in [PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Mode.TAXI]:
			var taken := p.taken_car if p.mode == PlayerModeSwitch.Mode.AUTO else {}
			cars.append_array(TakenCar.points(taken, p.position, p.yaw))
	if life.vehicles != null:
		life.vehicles.extra_origins = origins
		life.vehicles.extra_obstacles = cars
	if life.citizens != null:
		life.citizens.extra_origins = origins


## The standing cars of all connected players ([method ProfileBroadcast.standing]) keep AI cars
## back.
func _park(players: Array[PlayerRecord]) -> void:
	if not is_instance_valid(life) or life.vehicles == null:
		return
	for p: PlayerRecord in players:
		var parked := ProfileBroadcast.standing(p)
		for spot: Dictionary in [parked, parked.get("fremd", {})]:
			if spot.has("x"):
				var at := Vector2(float(spot["x"]), float(spot["z"]))
				var points := TakenCar.points(spot, at, float(spot["yaw"]))
				life.vehicles.extra_obstacles.append_array(points)
