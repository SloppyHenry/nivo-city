class_name MetroWalk
extends RefCounted
## The figure below the ground: down the stairs, along the platform, into a train, riding and
## out again. The surface only knows one ground height per point, so from the first step on the
## rules of rooms apply ([InteriorBody]) at the real place. In a train the place in the car
## counts; every physics step it is carried along ([method carry]) before the figure walks.

enum Where { STREET, STATION, TRAIN }

## Around the opening at the street these rules begin and end (across, along) in m.
const ENTER := Vector2(1.15, 4.5)
const LEAVE := 4.8
const SIDE := 1.5
## Doors count as open from here on.
const OPEN := 0.6
## Half width of the way through a door (m).
const DOOR_HALF := 0.42
## Beside the middle of the car: here one is in it, out of it again, and pushed to when the
## door closes (m).
const IN := 1.55
const OUT := 1.72
const CLEAR := 0.72
## A closing door pushes this far in one physics step (m).
const PUSH := 0.03
## In a tunnel the middle of the figure stays this far behind the edge of the walkway (m).
const TUNNEL_ROOM := 0.12

var where := Where.STREET
var layout: MetroLayout
var trains: Array[MetroTrain] = []
var chambers: Dictionary[String, MetroChamber] = {}
## Riding: train, car and place in the car as the route sees it (-z ahead).
var train: MetroTrain = null
var car := 0
var local := Vector3.ZERO
## Room around the camera in a car (m).
const LENS := 0.22
## Highest place of the camera in a car: below the screens, the lamps and the slopes (m).
const HEAD := 2.54
static var _lens: SphereShape3D
## Seat the figure is on, -1 without one.
var seat := -1
## Clock second the cars were moved to last.
var now := 0.0
## Turn of the car in the last step.
var _turn := 0.0
var _hall: MetroLayout.Hall = null


func _init(p_layout: MetroLayout) -> void:
	layout = p_layout


func below() -> bool:
	return where != Where.STREET


## Replaces the step from [param from] to [param to]; null on the street.
func block(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Variant:
	if where == Where.STREET and not _enters(to):
		return null
	if where == Where.TRAIN:
		return _in_train(space, from, to)
	var at := _at_edge(InteriorBody.move(space, from, to))
	if train != null:
		return _in_train(space, at, at)
	if _leaves(at):
		where = Where.STREET
		return null
	return at


## Camera from [param pivot] to [param at] without looking through walls.
func clip(space: PhysicsDirectSpaceState3D, pivot: Vector3, at: Vector3) -> Vector3:
	if where != Where.TRAIN:
		return InteriorBody.clip_camera(space, pivot, at)
	var room := _room()
	var to_car := train.cars[car].affine_inverse()
	var a := room.to_global(_flip(to_car * pivot))
	var end := to_car * at
	end.y = minf(end.y, HEAD)  # the camera is held there ([member OrbitCamera.head_y])
	var b := room.to_global(_flip(end))
	return pivot + (at - pivot) * _free_way(space, a, b)


## Share of the way from [param a] to [param b] for a camera with some room around it: between
## the thin panes and poles of a car a ray would lead it right beside or into them.
static func _free_way(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	if _lens == null:
		_lens = SphereShape3D.new()
		_lens.radius = LENS
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _lens
	q.transform.origin = a
	if not space.intersect_shape(q, 1).is_empty():
		var hit := InteriorBody.clip_camera(space, a, b)
		return a.distance_to(hit) / maxf(a.distance_to(b), 0.001)
	q.motion = b - a
	return space.cast_motion(q)[0]


## Takes the passenger along with the car. Returns the new place and by how much the car
## turned; null when nobody rides.
func carry() -> Variant:
	if where != Where.TRAIN:
		return null
	_clear_doors()
	var yaw := yaw_of(train.cars[car])
	var by := wrapf(yaw - _turn, -PI, PI)
	_turn = yaw
	return {"at": train.cars[car] * local, "turn": by}


## Puts the figure on the platform of [param hall] (loading a game, back in a session);
## returns the place in the world.
func put_in_station(hall: MetroLayout.Hall) -> Vector3:
	where = Where.STATION
	train = null
	seat = -1
	_hall = hall
	return hall.xf * MetroRules.platform_spot()


func reset() -> void:
	where = Where.STREET
	train = null
	seat = -1


## Onto seat [param i] with the hips at [param spot] of the car (x, z).
func sit(i: int, spot: Vector2) -> void:
	seat = i
	local = Vector3(spot.x, MetroChamber.FLOOR, spot.y)


## Back into the aisle, [param aside] m from its middle.
func get_up(aside: float) -> void:
	seat = -1
	local.x = signf(local.x) * aside


## Own place for the server ([MetroPlace]); {} on the street.
func place(at: Vector3) -> Dictionary:
	match where:
		Where.TRAIN:
			return MetroPlace.in_train(train.line.id, train.index, car, local)
		Where.STATION:
			var hall := layout.nearest(Vector2(at.x, at.z))
			return MetroPlace.in_station(hall.xf.origin, at)
	return {}


func _enters(to: Vector3) -> bool:
	for s: MetroLayout.Shaft in layout.shafts:
		if not s.used or absf(to.x - s.xf.origin.x) + absf(to.z - s.xf.origin.z) > 12.0:
			continue
		var p := s.xf.affine_inverse() * to
		if absf(p.x) < ENTER.x and p.z > -ENTER.y and p.z < MetroLayout.OPENING.y * 0.5:
			where = Where.STATION
			_hall = layout.hall(s.station)
			return true
	return false


func _leaves(at: Vector3) -> bool:
	for s: MetroLayout.Shaft in layout.shafts:
		if s.used and s.station == _hall.id:
			var p := s.xf.affine_inverse() * at
			if p.y > -0.5 and p.z < -ENTER.y and (p.z < -LEAVE or absf(p.x) > SIDE):
				return true
	return false


## Nobody steps off the platform, except through an open door ([member train] is set then), or
## off the walkway of a tunnel.
func _at_edge(at: Vector3) -> Vector3:
	var p := _hall.xf.affine_inverse() * at
	if absf(p.z) > _hall.length * 0.5:
		_hall = layout.nearest(Vector2(at.x, at.z))
		p = _hall.xf.affine_inverse() * at
		if absf(p.z) > _hall.length * 0.5:
			return layout.native.call(&"on_walkway", at, TUNNEL_ROOM)
	var side := signf(p.x)
	var edge := MetroLayout.EDGE + InteriorBody.RADIUS
	if absf(p.x) >= edge or p.y > MetroLayout.PLATFORM + 2.0:
		return at
	for t: MetroTrain in trains:
		if t.door >= OPEN and _hall.id == t.line.stops[t.stop] and _through(t, at):
			return at
	return _hall.xf * Vector3(side * edge, p.y, p.z)


## Whether [param at] is in front of an open door of [param t]; boards when far enough in.
func _through(t: MetroTrain, at: Vector3) -> bool:
	for n: int in t.cars.size():
		var l := t.cars[n].affine_inverse() * at
		if absf(l.z) > 7.0 or signf(l.x) != t.side:
			continue
		for z: float in MetroChamber.DOORS:
			if absf(l.z - z) < DOOR_HALF and absf(l.x) < 2.2:
				if absf(l.x) < IN:
					_board(t, n, l)
				return true
	return false


func _board(t: MetroTrain, n: int, l: Vector3) -> void:
	where = Where.TRAIN
	train = t
	car = n
	local = l
	_turn = yaw_of(t.cars[n])


func _in_train(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Vector3:
	if seat >= 0:
		return train.cars[car] * local
	var room := _room()
	var xf := train.cars[car]
	var inverse := xf.affine_inverse()
	room.open(_model_side() if train.door >= OPEN else 0.0)
	var a := room.to_global(_flip(inverse * from))
	var b := room.to_global(_flip(inverse * to))
	local = _flip(room.to_local(InteriorBody.move(space, a, b)))
	_cross()
	var at := train.cars[car] * local
	if absf(local.x) > OUT:
		_hall = layout.nearest(Vector2(at.x, at.z))
		where = Where.STATION
		train = null
	return at


## Through the bellows into the next car (`metro/gangway.rs`).
func _cross() -> void:
	var v: PackedFloat64Array = train.line.native.call(&"cross", train.index, car, now, local)
	if int(v[0]) != car:
		car = int(v[0])
		_turn = yaw_of(train.cars[car])
	local = Vector3(v[1], v[2], v[3])


## A closing door gently pushes whoever stands in it to the nearer side.
func _clear_doors() -> void:
	if train.door >= OPEN or absf(local.x) <= CLEAR:
		return
	if absf(local.x) < MetroChamber.DOOR_X + 0.1 or train.stop < 0:
		_push_to(signf(local.x) * CLEAR)
	else:
		_push_to(signf(local.x) * (OUT + 0.1))


## Sideways a little; at once only when the train has left with somebody in the door.
func _push_to(x: float) -> void:
	local.x = x if train.stop < 0 else move_toward(local.x, x, PUSH)


func _room() -> MetroChamber:
	return chambers[MetroTrain.file_of(car, train.cars.size())]


## Side of the platform as the model of this car sees it.
func _model_side() -> float:
	return -train.side if MetroTrain.is_turned(car) else train.side


## Between the car as the route sees it and its model (the first one is turned round).
func _flip(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z) if MetroTrain.is_turned(car) else p


static func yaw_of(xf: Transform3D) -> float:
	return atan2(xf.basis.z.x, xf.basis.z.z)
