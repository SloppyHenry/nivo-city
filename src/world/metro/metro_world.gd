class_name MetroWorld
extends Node3D
## The subway in the game: stations, tunnels and trains from the map, and the way of the own
## figure through them ([MetroWalk]). Where the trains are follows from the server's clock.
## On the street only the stairs are drawn; the rest appears next to them or below.

## This near to stairs the station below them is shown (m).
const STAIRS_NEAR := 40.0
## Streets count as finished once they stay the same for so long (s).
const CALM := 1.0
## State of streets without a [RoadStore]; they never change.
const NO_STORE := -2
## Further away from all stairs than this the street cannot be seen from below (m).
const SEALED := 11.0
## Nothing closer to the camera than this (m) is drawn, in a car more: its poles and walls.
const NEAR := 0.05
const NEAR_RIDING := 0.35
## Getting on or off, the light in the tunnels changes this much per second at most.
const LIGHT_SPEED := 0.8

var layout: MetroLayout
var walk: MetroWalk
var trains: Array[MetroTrain] = []
var stations: Array[MetroStation] = []
var tunnels: MetroTunnels
var light := MetroLight.new()
var lamps := MetroLamps.new()
## Second shown right now.
var now := 0.0
## `func() -> float`: the server's clock.
var clock: Callable = Callable()
var _interiors: InteriorGame
var _avatar: AvatarController = null
var _time := MetroClock.new()
## How much the light of a car counts, 0 outside of it.
var _riding := 0.0
## Streets of the city, the state of them the entrances were put on, how long it lasts (s) and
## how many stations are done.
var _road: RoadHeight = null
var _stamp := -1
var _calm := 0.0
var _settled := 0


## Adds the subway of the running map to [param scene]; null if there is none.
static func attach(scene: Node3D, interiors: InteriorGame, p_clock: Callable) -> MetroWorld:
	var plan := MetroLayout.active()
	if plan == null:
		return null
	var out := MetroWorld.new()
	out.name = "UBahn"
	out.layout = plan
	out.clock = p_clock
	out._interiors = interiors
	out.light.setup(scene)
	var life := scene.get_node_or_null("CityLife") as CityLife
	out._road = life.road if life != null else null
	out._build()
	scene.add_child(out)
	interiors.metro = out
	return out


func _build() -> void:
	# Before the figure's own step, so it walks in the car that has already moved.
	process_physics_priority = -10
	walk = MetroWalk.new(layout)
	for h: MetroLayout.Hall in layout.halls:
		var station := MetroStation.create(h, layout, _color_of(h))
		var modules := roundi(h.length / MetroKit.MODULE)
		station.inside.add_child(MetroPosters.create(stations.size(), h.wall, modules))
		station.inside.add_child(MetroFurniture.create(h, layout, func() -> float: return now))
		station.inside.visible = false
		stations.append(station)
		add_child(station)
	tunnels = MetroTunnels.create(layout)
	tunnels.visible = false
	add_child(tunnels)
	for line: MetroLayout.Line in layout.lines:
		for i: int in line.trains:
			trains.append(MetroTrain.create(line, i))
			add_child(trains[-1])
	add_child(lamps)
	walk.trains = trains
	for file: String in [MetroTrain.END_CAR, MetroTrain.MIDDLE_CAR]:
		walk.chambers[file] = MetroChamber.create(file, walk.chambers.size())
		add_child(walk.chambers[file])


## Terrain and streets of a map only arrive with its street editor, after the subway: once the
## streets stay as they are, all entrances are put on them, one station per call.
func _settle(delta: float) -> void:
	var store := _road.store() if _road != null else null
	if _road == null or store != null and not store.is_ready():
		return
	var stamp := NO_STORE if store == null else store.stamp
	if stamp != _stamp:
		_stamp = stamp
		_calm = 0.0
		_settled = 0
	_calm += delta
	if _calm >= CALM and _settled < stations.size():
		stations[_settled].settle(_road)
		_settled += 1


func _color_of(h: MetroLayout.Hall) -> Color:
	for line: MetroLayout.Line in layout.lines:
		if h.id in line.stops:
			return line.color
	return NeonPalette.NEON_CYAN


func _exit_tree() -> void:
	light.clear()


func _physics_process(delta: float) -> void:
	_time.step(delta, float(clock.call()) if clock.is_valid() else _time.now + delta)
	now = _time.now
	_settle(delta)
	var avatar := _interiors.avatar()
	if not is_same(avatar, _avatar):
		_avatar = avatar
		walk.reset()
	var eye := _eye()
	var near := _stairs_distance(eye)
	var shown := walk.below() or near < STAIRS_NEAR
	_show(eye, shown)
	if shown:
		_run_trains(eye)
		_dress_trains(delta)
	if _avatar != null:
		_carry()
		_avatar.swim.off = walk.below()
		_avatar.camera.enclosed = walk.below()
		_look_in_train(walk.where == MetroWalk.Where.TRAIN)
		var street := layout.nearest(Vector2(eye.x, eye.z)).xf.origin.y + MetroLayout.STREET
		var depth := street - _avatar.position.y if walk.below() else 0.0
		var riding := float(walk.where == MetroWalk.Where.TRAIN)
		_riding = move_toward(_riding, riding, LIGHT_SPEED * delta)
		light.update(_avatar.camera, depth, near > SEALED, _riding)
		for s: MetroStation in stations:
			s.set_glow(MetroLight.is_steady(depth))
	else:
		light.clear()


## On a seat the camera looks past a point this share of the way to the middle of the car.
const SEAT_ASIDE := 0.7


## In a car the camera looks past the shoulder, and the figure is not in its way.
func _look_in_train(riding: bool) -> void:
	var camera := _avatar.camera
	if riding != camera.riding:
		camera.near = NEAR_RIDING if riding else NEAR
	camera.riding = riding
	camera.head_y = INF
	camera.aside = Vector3.ZERO
	if riding:
		var car := walk.train.cars[walk.car]
		camera.head_y = (car * Vector3(0.0, MetroWalk.HEAD, walk.local.z)).y
		if walk.seat >= 0:
			camera.aside = car.basis * Vector3(-walk.local.x * SEAT_ASIDE, 0.0, 0.0)


## Replaces a step of the figure; null on the street ([member AvatarController.blocker]).
func block(from: Vector3, to: Vector3) -> Variant:
	return walk.block(get_world_3d().direct_space_state, from, to)


func clip(pivot: Vector3, at: Vector3) -> Vector3:
	return walk.clip(get_world_3d().direct_space_state, pivot, at)


## Own place for server and save game, {} on the street.
func place() -> Dictionary:
	return walk.place(_avatar.position) if is_instance_valid(_avatar) else {}


## Puts [param avatar] back to the saved place [param p]; false if it is none down here.
func enter_saved(p: Dictionary, avatar: AvatarController) -> bool:
	if not MetroPlace.is_metro(p) or avatar == null:
		return false
	var at := avatar.position
	var hall := layout.nearest(Vector2(at.x, at.z))
	if hall == null:
		return false
	_avatar = avatar
	avatar.position = walk.put_in_station(hall)
	if not MetroPlace.is_train(p):
		var kept := MetroPlace.spot(p)
		if kept.distance_to(hall.xf.origin) < hall.length * 0.5 + MetroRules.STATION_REACH:
			avatar.position = kept
	avatar.stairs.reset()
	return true


## World pose {at, yaw} of another player at [param p]: [param xz] and [param y] are the place
## in the car or in the world, [param yaw] is relative to the car or the world.
func pose_of(p: Dictionary, xz: Vector2, y: float, yaw: float) -> Dictionary:
	if not MetroPlace.is_train(p):
		return {"at": Vector3(xz.x, y, xz.y), "yaw": yaw}
	var car := _car_of(p)
	return {"at": car * Vector3(xz.x, y, xz.y), "yaw": yaw + MetroWalk.yaw_of(car)}


## Turn of the car at [param p], 0 in a station.
func yaw_at(p: Dictionary) -> float:
	return MetroWalk.yaw_of(_car_of(p)) if MetroPlace.is_train(p) else 0.0


## Whether [param player] sits in the train of [param p].
func is_seated(p: Dictionary, player: String) -> bool:
	if not MetroPlace.is_train(p):
		return false
	var id := MetroPlace.numbers(p)
	return not MetroCabin.seat_of(id.x, id.y, player).is_empty()


func _car_of(p: Dictionary) -> Transform3D:
	var id := MetroPlace.numbers(p)
	for t: MetroTrain in trains:
		if t.line.id == id.x and t.index == id.y:
			return t.cars[clampi(int(p["stock"]), 0, t.cars.size() - 1)]
	return Transform3D.IDENTITY


## From the street only the platform below the stairs can be seen, no tunnel.
func _run_trains(eye: Vector3) -> void:
	var reach := MetroTunnels.NEAR if walk.below() else MetroTrain.NEAR
	var states := {}
	for t: MetroTrain in trains:
		if not states.has(t.line):
			states[t.line] = t.line.native.call(&"trains", now)
		t.update(now, states[t.line], eye, reach)


## Close to the camera, which may be another one than the figure's.
func _dress_trains(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := _eye() if cam == null else cam.global_position
	for t: MetroTrain in trains:
		t.dress(now, delta, eye, layout)
	lamps.update(trains, eye)
	walk.now = now


func _carry() -> void:
	var by: Variant = walk.carry()
	if by == null:
		return
	_avatar.position = by["at"]
	_avatar.yaw = wrapf(_avatar.yaw + float(by["turn"]), -PI, PI)
	_avatar.camera.yaw = wrapf(_avatar.camera.yaw + float(by["turn"]), -PI, PI)


func _eye() -> Vector3:
	if _avatar != null:
		return _avatar.position
	var cam := get_viewport().get_camera_3d()
	return Vector3.ZERO if cam == null else cam.global_position


func _stairs_distance(eye: Vector3) -> float:
	var best := INF
	for s: MetroLayout.Shaft in layout.shafts:
		if s.used:
			var d := s.xf.origin - eye
			best = minf(best, Vector2(d.x, d.z).length())
	return best


func _show(eye: Vector3, on: bool) -> void:
	var below := walk.below()
	for s: MetroStation in stations:
		var d := s.hall.xf.origin.distance_to(eye)
		s.inside.visible = on and d < (MetroTunnels.NEAR if below else 90.0)
		s.mouths.visible = d < MetroTunnels.NEAR
	for t: MetroTrain in trains:
		t.visible = on
	tunnels.visible = below
	if below:
		tunnels.update(eye)
