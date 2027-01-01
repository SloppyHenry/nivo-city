class_name Citizen
extends Node3D
## A person in the city: connects brain (logic) and body (display).
##
## The body is a child, the brain a RefCounted. Progress lives in
## [method advance] so tests can drive it without frames.

## Turning speed of the person in rad/s.
const TURN_SPEED: float = 10.0
## Speed at which the person is lifted over the kerb.
const LIFT_SPEED: float = 4.0
## State of the brain while crossing a street.
const STATE_CROSS: StringName = &"cross"
## Height of the hand for the start of the leash; x follows CitizenParts.ARM_OFFSET_X.
const HAND_HEIGHT: float = 0.65
## Code of [code]Hit::code[/code] for somebody in the water.
const IN_WATER := 4

## This person's brain (logic, not a node).
var brain: CitizenBrain
## The visible body as a child.
var body: CitizenBody
## Das Profil dieser Person.
var profile: CitizenProfile
## The little dog on the leash, if the profile has a dog.
var dog: Dog = null
## The leader this person follows; null for a leader.
var leader: Citizen = null
## The group slot of this companion; 0 for the leader.
var slot: int = 0
## Sidewalk height at which the person stands outside of streets.
var sidewalk_y: float = 0.18
## Computes in Rust: the spawner with the [code]CrowdSimNative[/code] ([NativeCrowd]).
var native_spawner: CitizenSpawner = null
## While this person is in the water ([CitizenSwim]); null on land.
var swim: CitizenSwim = null
## Current height of the person above the ground.
var _ground_y: float = 0.0
var _feet := FootSnap.new()


## Builds brain and body and starts the person at [start_node].
## The sidewalk height comes from the graph ([member SidewalkGraph.sidewalk_y]).
func setup(
	p_profile: CitizenProfile,
	graph: SidewalkGraph,
	traffic: TrafficLightController,
	rng: RandomNumberGenerator,
	id: int,
	start_node: int
) -> void:
	profile = p_profile
	sidewalk_y = graph.sidewalk_y
	body = CitizenBody.new()
	add_child(body)
	body.setup(profile)
	brain = CitizenBrain.new()
	brain.setup(graph, traffic, rng, id, profile.walk_speed, start_node)
	_ground_y = sidewalk_y
	_apply_position()
	rotation.y = atan2(brain.heading.x, brain.heading.y)
	if profile.has_dog:
		dog = Dog.new()
		add_child(dog)
		dog.setup(profile, brain.position, brain.heading)


## Like [method setup], but the brain computes in Rust ([NativeCrowd]): here only body,
## dog and a brain as data carrier (position, heading, movement).
func setup_native(
	p_profile: CitizenProfile,
	graph: SidewalkGraph,
	id: int,
	start_node: int,
	with_body: bool = true
) -> void:
	profile = p_profile
	sidewalk_y = graph.sidewalk_y
	set_process(false)
	brain = CitizenBrain.new()
	brain.walker_id = id
	brain.speed = profile.walk_speed
	brain.position = graph.nodes[start_node]
	_ground_y = sidewalk_y
	_apply_position()
	if not with_body:
		return
	body = CitizenBody.new()
	add_child(body)
	body.setup(profile)
	if profile.has_dog:
		dog = Dog.new()
		add_child(dog)
		dog.setup(profile, brain.position, brain.heading)


## Position and heading from Rust ([param st] from [param k], see [NativeCrowd]).
func move_native(st: PackedFloat32Array, k: int) -> void:
	brain.position = Vector2(st[k], st[k + 1])
	brain.heading = Vector2(st[k + 4], st[k + 5])
	brain.moving = st[k + 6] > 0.5
	brain.native_crossing = st[k + 7] > 0.5
	_ground_y = st[k + 2]
	# In the water the simulation knows the height, on land what is drawn there.
	var free := body == null or int(st[k + 20]) == IN_WATER
	var y := _ground_y if free else _feet.height(st[k], st[k + 1], _ground_y)
	position = Vector3(st[k], y, st[k + 1])
	rotation.y = st[k + 3]
	if body != null:
		visible = int(st[k + 18]) != CitizenBody.INSIDE


## Stops the clips of the figure while nobody sees it.
func rest(on: bool) -> void:
	if body != null:
		body.process_mode = PROCESS_MODE_DISABLED if on else PROCESS_MODE_INHERIT


## Takes over the state from Rust ([param st] from [param k], see [NativeCrowd]); body
## and dog only with [param animate] (not on the server). [param delta] covers [param frames]
## steps since the last call.
func apply_native(
	st: PackedFloat32Array, k: int, delta: float, animate: bool, frames: float = 1.0
) -> void:
	move_native(st, k)
	if not animate or body == null:
		return
	body.animate(delta, st[k + 8] * frames, brain.moving)
	body.gesture(delta, st[k + 10], st[k + 11] - rotation.y, st[k + 12], st[k + 13] - rotation.y)
	body.pose_at(delta, int(st[k + 18]))
	CitizenKo.show_on(body, st[k + 21], int(st[k + 20]) == CitizenKo.OUT)
	CitizenRise.show_on(body, int(st[k + 22]), st[k + 23], st[k + 24])
	body.react(int(st[k + 25]), st[k + 26] - rotation.y)
	CitizenSwim.show_on(self, int(st[k + 25]), delta)
	if dog != null:
		dog.owner_wet = swim != null and CitizenSwim.in_water(int(st[k + 25]))
		dog.act(int(st[k + 14]), Vector2(st[k + 15], st[k + 16]), st[k + 17])
		var speed: float = profile.walk_speed if brain.moving else 0.0
		dog.advance(delta, brain.position, brain.heading, speed, _ground_y, hand_world())


## Whether the person runs on frame time.
func _process(delta: float) -> void:
	advance(delta)


## Progress: a companion follows the leader, otherwise brain and display.
func advance(delta: float) -> void:
	if native_spawner != null:
		NativeCrowd.advance_one(native_spawner, brain.walker_id, delta)
		return
	if leader != null:
		_follow_leader(delta)
		return
	var before: Vector2 = brain.position
	brain.update(delta)
	_present(delta, before)


## This person follows [p_leader] at group slot [p_slot] at the same speed.
func follow(p_leader: Citizen, p_slot: int) -> void:
	leader = p_leader
	slot = p_slot
	profile.walk_speed = p_leader.profile.walk_speed
	brain.speed = p_leader.brain.speed


## A companion takes over position, heading and movement of the leader.
func _follow_leader(delta: float) -> void:
	var heading: Vector2 = leader.brain.heading
	var side: Vector2 = Vector2(heading.y, -heading.x)
	var off: Vector2 = GroupPlanner.offset(slot)
	var target: Vector2 = leader.brain.position + side * off.x + heading * off.y
	var before: Vector2 = brain.position
	brain.position = target
	brain.heading = heading
	brain.moving = leader.brain.moving
	_ground_y = leader._ground_y
	_apply_position()
	_present(delta, before)


## Display after the brain update: ground lift, turning, animation, dog.
func _present(delta: float, before: Vector2) -> void:
	var moved: float = before.distance_to(brain.position)
	var ziel: float = 0.0
	if not brain.is_crossing():
		ziel = sidewalk_y
	_ground_y = move_toward(_ground_y, ziel, LIFT_SPEED * delta)
	_apply_position()
	rotation.y = lerp_angle(
		rotation.y, atan2(brain.heading.x, brain.heading.y), minf(1.0, TURN_SPEED * delta)
	)
	body.animate(delta, moved, brain.moving)
	if dog != null:
		var speed: float = profile.walk_speed if brain.moving else 0.0
		dog.advance(delta, brain.position, brain.heading, speed, _ground_y, hand_world())


## Flags for [TrafficCodec]: walking, crossing the street (companions like their leader).
func mirror_flags() -> int:
	var lead := self if leader == null else leader
	var flags := TrafficCodec.MOVING if lead.brain.moving else 0
	if lead.brain.is_crossing():
		flags |= TrafficCodec.CROSSING
	return flags


## Guest in multiplayer: shows the person at [param pos] facing [param yaw]; animation,
## kerb and dog run here, the position comes from the server; [param base]: height of the street.
func mirror(delta: float, pos: Vector2, yaw: float, flags: int, base := 0.0) -> void:
	var moving := flags & TrafficCodec.MOVING != 0
	var moved := Vector2(position.x, position.z).distance_to(pos)
	var ziel := 0.0 if flags & TrafficCodec.CROSSING != 0 else sidewalk_y
	_ground_y = move_toward(_ground_y, ziel, LIFT_SPEED * delta)
	var act := CitizenReact.from_byte(flags >> TrafficCodec.ACT_SHIFT)
	var wet := CitizenSwim.in_water(int(act.x))
	var y := base + _ground_y
	if wet and swim != null:
		y = swim.height(pos, int(act.x), y, delta)
	elif not wet:
		y = _feet.height(pos.x, pos.y, y)
	position = Vector3(pos.x, y, pos.y)
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, TURN_SPEED * delta))
	body.animate(delta, moved, moving)
	var greet := CitizenBody.GREET_TIME * 0.5 if flags & TrafficCodec.GREET != 0 else 0.0
	var stumble := CitizenBody.STUMBLE_TIME * 0.5 if flags & TrafficCodec.STUMBLE != 0 else 0.0
	body.gesture(delta, greet, 0.0, stumble, PI)
	var pose_bits := flags & (TrafficCodec.POSE_MASK | TrafficCodec.GESTURE)
	visible = pose_bits != TrafficCodec.INSIDE
	var pose := 0
	if pose_bits == TrafficCodec.TALK:
		pose = CitizenBody.TALK
	elif pose_bits == TrafficCodec.EAT:
		pose = CitizenBody.EAT
	elif pose_bits == TrafficCodec.LOOK:
		pose = CitizenBody.LOOK
	elif pose_bits == TrafficCodec.SIT:
		pose = CitizenBody.SIT
	elif pose_bits == TrafficCodec.BEND:
		pose = CitizenBody.BEND
	body.pose_at(delta, pose)
	var out := pose_bits == TrafficCodec.KNOCKED_OUT
	CitizenKo.show_on(body, 1.0 if out else 0.0, out)
	body.react(int(act.x), act.y)
	CitizenSwim.show_on(self, int(act.x), delta)
	if dog != null:
		dog.owner_wet = wet
		var heading := Vector2(sin(yaw), cos(yaw))
		var bark := CitizenBody.GREET_TIME if flags & TrafficCodec.BARK != 0 else 0.0
		dog.set_bark(bark)
		var speed: float = profile.walk_speed if moving else 0.0
		dog.advance(delta, pos, heading, speed, base + _ground_y, hand_world())


## World position of the hand the leash starts from.
func hand_world() -> Vector3:
	var local: Vector3 = Vector3(CitizenParts.ARM_OFFSET_X, HAND_HEIGHT, 0.0)
	return position + Basis(Vector3.UP, rotation.y) * local * profile.height_scale


## Sets the node position from brain position and ground height.
func _apply_position() -> void:
	var at := brain.position
	var y := _ground_y if body == null else _feet.height(at.x, at.y, _ground_y)
	position = Vector3(at.x, y, at.y)


## On teardown, clean up the brain so no reference cycle is left behind.
func _exit_tree() -> void:
	_release_brain()


## free() also outside the tree: NOTIFICATION_PREDELETE cleans up the brain.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_brain()


## Releases the brain's references; may be called repeatedly.
func _release_brain() -> void:
	if brain != null:
		brain.teardown()
		brain = null


## Feet leave prints in the snow ([SnowTrails]).
func _enter_tree() -> void:
	add_to_group(SnowTrails.FEET)
