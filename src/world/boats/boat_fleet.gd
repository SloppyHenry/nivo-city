class_name BoatFleet
extends Node3D
## All boats of the map as the server lists them ([BoatMessage]): free ones lie on the water,
## those of other players go where `mitspieler` shows their driver, who sits at the helm. The
## own one is steered by [BoatController].

## Boats further from the camera than this stand still (m).
const ACTIVE := 300.0
## Another boat this close can be in the way (m).
const NEAR := 25.0
## A figure this much above or below the water does not touch the hull (m).
const DECK := 1.6
## The hull for walkers: two boxes of car size this far fore and aft (m).
const BOX := 1.9

var others: RemotePlayers
var own_id := ""
## Number of the boat this player drives; -1 = none.
var own := -1:
	set(value):
		own = value
		for boat: BoatNode in boats:
			boat.set_meta(WaveHull.OWN_META, boat.nr == own)
var boats: Array[BoatNode] = []
var _solids: RefCounted


func setup(solids: RefCounted, p_others: RemotePlayers) -> void:
	_solids = solids
	others = p_others


## Takes over the server's list. The own boat keeps its place while driving.
func show_list(list: Array) -> void:
	var seen := 0
	for raw: Variant in list:
		var entry := BoatMessage.clean(raw)
		if entry.is_empty() or int(entry["nr"]) != seen:
			continue
		seen += 1
		if boats.size() < seen:
			var made := BoatNode.new()
			made.setup(seen - 1, _solids)
			boats.append(made)
			add_child(made)
		_update(boats[seen - 1], entry)
	while boats.size() > seen:
		(boats.pop_back() as BoatNode).queue_free()


func _update(boat: BoatNode, entry: Dictionary) -> void:
	var was := boat.driver
	boat.driver = entry["driver"]
	if boat.nr == own:
		return
	var pose: Vector3 = entry["pose"]
	var at := Vector2(pose.x, pose.y)
	if boat.driver.is_empty() or was != boat.driver:
		boat.place(at, pose.z)


## Boat driven by this player according to the server; null = none.
func mine() -> BoatNode:
	for boat: BoatNode in boats:
		if boat.driver == own_id and not own_id.is_empty():
			return boat
	return null


## Nearest free boat within reach of [param at] at height [param y]; null = none.
func free_near(at: Vector2, y: float) -> BoatNode:
	var best: BoatNode = null
	var best_d := BoatPhysics.REACH
	for boat: BoatNode in boats:
		if not boat.driver.is_empty() or y > boat.level + BoatPhysics.REACH:
			continue
		var d := BoatPhysics.distance(boat.pose(), at)
		if d <= best_d:
			best = boat
			best_d = d
	return best


## Poses of the other boats near [param boat].
func around(boat: BoatNode) -> PackedVector3Array:
	var out := PackedVector3Array()
	for b: BoatNode in boats:
		if b != boat and b.physics.position.distance_to(boat.physics.position) < NEAR:
			out.append(b.pose())
	return out


## Boxes Vector3(x, z, yaw) a figure at [param at] with feet at [param y] walks or swims against.
func boxes(at: Vector2, y: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b: BoatNode in boats:
		if absf(y - b.level) > DECK or b.physics.position.distance_to(at) > NEAR:
			continue
		var yaw := b.physics.yaw
		var f := Vector2(sin(yaw), cos(yaw)) * BOX
		for side: float in [-1.0, 1.0]:
			var p := b.physics.position + f * side
			out.append(Vector3(p.x, p.y, yaw))
	return out


func _physics_process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for boat: BoatNode in boats:
		if cam != null and cam.global_position.distance_to(boat.global_position) > ACTIVE:
			continue
		if boat.nr != own and boat.driver.is_empty():
			boat.follow(boat.physics.position, boat.physics.yaw, delta)
			boat.show_pose(delta)
		boat.report()


## Boats of other players go along with the smoothed figure of their driver.
func _process(delta: float) -> void:
	if others == null:
		return
	for boat: BoatNode in boats:
		if boat.nr == own or boat.driver.is_empty() or boat.driver == own_id:
			continue
		var figure := others.figure(boat.driver)
		if figure == null or figure.mode != PlayerModeSwitch.Mode.BOOT or not figure.visible:
			continue
		boat.follow(Vector2(figure.position.x, figure.position.z), figure.rotation.y, delta)
		boat.show_pose(delta)
		figure.transform = boat.transform.translated_local(boat.helm(figure.body))
