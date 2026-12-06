class_name TrafficFeed
extends RefCounted
## Der Server rechnet Autos und Leute (docs/server/VERKEHR_SYNC.md): sendet jedem Gast,
## der draußen ist, die Lage im Umkreis ([constant INTERVAL]) und alle Autos
## ([constant FAR_EVERY]); meldet die Gäste der Simulation als Aktivitätszentren und
## Hindernisse.

const INTERVAL := 0.2
## Jeder so vielte Takt trägt alle Autos (Vogelsicht sieht weit).
const FAR_EVERY := 5
const CAR_NEAR_M := 200.0
const PERSON_NEAR_M := 180.0

## Quelle der Simulation (beim Host die eigene Welt).
var life: CityLife
var _wait: float = 0.0
var _beat: int = 0


func _init(p_life: CityLife) -> void:
	life = p_life


## Fällige `verkehr`-Nachrichten nach [param delta] Sekunden für [param players].
func tick(delta: float, players: Array[PlayerRecord]) -> Array[Dictionary]:
	var guests := _guests(players)
	_steer(guests)
	var out: Array[Dictionary] = []
	_wait -= delta
	if _wait > 0.0 or not is_instance_valid(life):
		return out
	_wait = maxf(_wait + INTERVAL, 0.0)
	var far := _beat % FAR_EVERY == 0
	_beat += 1
	for p: PlayerRecord in guests:
		ServerProfil.begin("f.packen")
		var data := pack_for(p.position, far)
		out.append(GameMessage.traffic(p.id, TrafficCodec.to_text(data)))
		ServerProfil.end("f.packen")
	return out


## Lage um [param at] im Format von [TrafficCodec]; [param all] = alle Autos. Rechnen
## Autos und Leute in Rust, packt Rust sie direkt aus seinem Stand.
func pack_for(at: Vector2, all: bool) -> PackedByteArray:
	var sim: RefCounted = null if life.vehicles == null else life.vehicles.sim
	var crowd: RefCounted = null if life.citizens == null else life.citizens.crowd
	if sim == null or crowd == null:
		return TrafficCodec.pack(cars_near(at, all), people_near(at))
	var data := PackedByteArray([TrafficCodec.VERSION])
	data.append_array(sim.call(&"pack_near", at, CAR_NEAR_M, all))
	data.append_array(crowd.call(&"pack_near", at, PERSON_NEAR_M))
	return data


## Autos um [param at]; [param all] = alle.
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


## Kennnummer eines Autos aus dem Node-Namen (`Vehicle<n>`, beim Spawnen vergeben).
static func car_id(v: Vehicle) -> int:
	return int(String(v.name).trim_prefix("Vehicle"))


static func _guests(players: Array[PlayerRecord]) -> Array[PlayerRecord]:
	var out: Array[PlayerRecord] = []
	for p: PlayerRecord in players:
		if p.connected and p.has_position and p.place.is_empty():
			if p.id != GameMessage.LOCAL_PLAYER:
				out.append(p)
	return out


## Gäste halten die Figuren um sich wach; Gäste im Auto sind Hindernisse.
func _steer(guests: Array[PlayerRecord]) -> void:
	if not is_instance_valid(life):
		return
	var origins: Array[Vector3] = []
	var cars: Array[Vector2] = []
	for p: PlayerRecord in guests:
		origins.append(Vector3(p.position.x, 0.0, p.position.y))
		if p.mode == PlayerModeSwitch.Mode.AUTO:
			cars.append(p.position)
	if life.vehicles != null:
		life.vehicles.extra_origins = origins
		life.vehicles.extra_obstacles = cars
	if life.citizens != null:
		life.citizens.extra_origins = origins
