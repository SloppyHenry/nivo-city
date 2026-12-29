extends "res://tests/test_case.gd"
## The figure in the tunnels of the subway (card 658): on every track it walks from station to
## station on the walkway that is drawn, neither in the ground nor above it, and never onto the rails.

const Maps := preload("res://tools/dev/ubahn/metro_map.gd")
const NEONTAL := "res://resources/karten/neontal"
## Way of the figure in one step (m) and how far its feet may be off the picture (m).
const PACE := 0.09
const OFF := 0.02
## Most steps for one metre of track (the outer side of a bend is longer), and how near (m) to
## the goal one has arrived: the push towards the rails keeps the figure a little off.
const PATIENCE := 30
const NEAR := 0.15

var _world: World3D
var _body: RID
var _shape: Shape3D


func after_each() -> void:
	MapSource.active_dir = ""
	MapSource.reset()
	MetroLayout.forget()
	GroundOpenings.use(null)


func test_feet_are_on_the_walkway_in_the_whole_net() -> void:
	for map: MapData in [Maps.make(), MapStore.load_map(NEONTAL)]:
		var layout := MetroLayout.of(map)
		var tracks: PackedFloat64Array = layout.native.call(&"tracks")
		assert_true(tracks.size() >= 4, "%s has tunnels" % map.map_name)
		for i: int in range(0, tracks.size(), 2):
			_walk_track(layout, int(tracks[i]), tracks[i + 1])
		MetroLayout.forget()


## Down one side of the tunnel and back on the other one.
func _walk_track(layout: MetroLayout, track: int, length: float) -> void:
	var n: int = layout.native.call(&"pieces", track)
	var parts: Array = layout.native.call(&"tunnel", track, 0, n)
	_open(parts[0])
	var space := _space()
	var worst := 0.0
	var steps := 0
	for side: float in [-1.0, 1.0]:
		var at := _beside(layout, track, 1.0 / length, side * 4.1)
		var m := 2.0
		while m < length - 1.0:
			var goal := _beside(layout, track, m / length, side * 4.1)
			# Always pushing towards the rails, as somebody does who is not careful.
			var rails := (_beside(layout, track, m / length, 0.0) - goal).normalized() * 0.03
			for k: int in PATIENCE:
				var way := (goal - at) * Vector3(1, 0, 1)
				if way.length() < NEAR:
					break
				var to := at + way.limit_length(PACE) + rails
				at = layout.native.call(
					&"on_walkway", InteriorBody.move(space, at, to), MetroWalk.TUNNEL_ROOM
				)
				steps += 1
			worst = maxf(worst, absf(at.y - _drawn(space, at)))
			assert_almost_eq(at.y, goal.y, 0.05, "track %d at %.0f m" % [track, m])
			assert_true(
				at.distance_to(goal) < 0.6,
				(
					"track %d side %d stuck at %.0f of %.0f m: %s, not %s"
					% [track, side, m, length, at, goal]
				)
			)
			if at.distance_to(goal) >= 0.6:
				break
			m += 1.0
	assert_true(steps > 100 and worst < OFF, "track %d: feet %.3f m off" % [track, worst])
	PhysicsServer3D.free_rid(_body)
	_world = null


## Height of the triangles below [param at].
func _drawn(space: PhysicsDirectSpaceState3D, at: Vector3) -> float:
	var from := at + Vector3.UP * 0.4
	var hit := space.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0)
	)
	return INF if hit.is_empty() else (hit["position"] as Vector3).y


## Place [param across] beside track [param track] at [param share] of its length.
func _beside(layout: MetroLayout, track: int, share: float, across: float) -> Vector3:
	var a: Vector3 = layout.native.call(&"track_point", track, share - 0.0005)
	var b: Vector3 = layout.native.call(&"track_point", track, share + 0.0005)
	var mid: Vector3 = layout.native.call(&"track_point", track, share)
	var right := ((b - a) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	return mid + right * across + Vector3.UP * MetroLayout.PLATFORM


func _open(faces: PackedVector3Array) -> void:
	_world = World3D.new()
	var shape := InteriorCollision.shape(faces)
	_body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(_body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(_body, _world.space)
	PhysicsServer3D.body_add_shape(_body, shape.get_rid())
	_shape = shape


## A motion test makes the physics server take over the new shapes at once.
func _space() -> PhysicsDirectSpaceState3D:
	PhysicsServer3D.body_test_motion(_body, PhysicsTestMotionParameters3D.new())
	return _world.direct_space_state
