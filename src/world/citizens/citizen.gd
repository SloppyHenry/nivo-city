class_name Citizen
extends Node3D
## Eine Person in der Stadt: verbindet Gehirn (Logik) und Körper (Anzeige).
##
## Der Körper ist ein Kind, das Gehirn ein RefCounted. Der Fortschritt steckt
## in [method advance], damit Tests ihn ohne Frames antreiben können.

## Drehgeschwindigkeit der Person in rad/s.
const TURN_SPEED: float = 10.0
## Geschwindigkeit, mit der die Person über den Bordstein gehoben wird.
const LIFT_SPEED: float = 4.0
## Zustand des Gehirns beim Überqueren einer Straße.
const STATE_CROSS: StringName = &"cross"
## Höhe der Hand für den Leinenanfang; x folgt CitizenParts.ARM_OFFSET_X.
const HAND_HEIGHT: float = 0.65

## Das Gehirn dieser Person (Logik, kein Node).
var brain: CitizenBrain
## Der sichtbare Körper als Kind.
var body: CitizenBody
## Das Profil dieser Person.
var profile: CitizenProfile
## Das Hündchen an der Leine, falls das Profil einen Hund hat.
var dog: Dog = null
## Die Anführer:in, der diese Person folgt; null bei einer Anführer:in.
var leader: Citizen = null
## Der Gruppen-Slot dieser Begleitung; 0 bei der Anführer:in.
var slot: int = 0
## Gehweghöhe, auf der die Person außerhalb von Straßen steht.
var sidewalk_y: float = 0.18
## Rechnet in Rust: der Spawner mit dem [code]CrowdSimNative[/code] ([NativeCrowd]).
var native_spawner: CitizenSpawner = null
## Aktuelle Höhe der Person über dem Boden.
var _ground_y: float = 0.0


## Baut Gehirn und Körper und startet die Person auf [start_node].
## Die Gehweghöhe kommt aus dem Graph ([member SidewalkGraph.sidewalk_y]).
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


## Wie [method setup], aber das Gehirn rechnet in Rust ([NativeCrowd]): hier nur Körper,
## Hund und ein Gehirn als Datenträger (Lage, Blick, Bewegung).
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


## Übernimmt den Stand aus Rust ([param st] ab [param k], siehe [NativeCrowd]); Körper
## und Hund nur mit [param animate] (nicht auf dem Server).
func apply_native(st: PackedFloat32Array, k: int, delta: float, animate: bool) -> void:
	brain.position = Vector2(st[k], st[k + 1])
	brain.heading = Vector2(st[k + 4], st[k + 5])
	brain.moving = st[k + 6] > 0.5
	brain.native_crossing = st[k + 7] > 0.5
	_ground_y = st[k + 2]
	position = Vector3(st[k], _ground_y, st[k + 1])
	rotation.y = st[k + 3]
	if not animate or body == null:
		return
	body.animate(delta, st[k + 8], brain.moving)
	if dog != null:
		var speed: float = profile.walk_speed if brain.moving else 0.0
		dog.advance(delta, brain.position, brain.heading, speed, _ground_y, hand_world())


## Läuft die Person mit der Framezeit.
func _process(delta: float) -> void:
	advance(delta)


## Fortschritt: Begleitung folgt der Anführer:in, sonst Gehirn und Darstellung.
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


## Diese Person folgt [p_leader] am Gruppen-Slot [p_slot] mit gleicher Geschwindigkeit.
func follow(p_leader: Citizen, p_slot: int) -> void:
	leader = p_leader
	slot = p_slot
	profile.walk_speed = p_leader.profile.walk_speed
	brain.speed = p_leader.brain.speed


## Begleitung übernimmt Position, Blick und Bewegung der Anführer:in.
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


## Darstellung nach dem Gehirn-Update: Bodenhebung, Drehung, Animation, Hund.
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


## Flags für [TrafficCodec]: geht, quert die Straße (Begleitungen wie ihre Anführer:in).
func mirror_flags() -> int:
	var lead := self if leader == null else leader
	var flags := TrafficCodec.MOVING if lead.brain.moving else 0
	if lead.brain.is_crossing():
		flags |= TrafficCodec.CROSSING
	return flags


## Gast im Mehrspieler: zeigt die Person an [param pos] mit Blick [param yaw]; Animation,
## Bordstein und Hund laufen hier, die Lage kommt vom Server.
func mirror(delta: float, pos: Vector2, yaw: float, flags: int) -> void:
	var moving := flags & TrafficCodec.MOVING != 0
	var moved := Vector2(position.x, position.z).distance_to(pos)
	var ziel := 0.0 if flags & TrafficCodec.CROSSING != 0 else sidewalk_y
	_ground_y = move_toward(_ground_y, ziel, LIFT_SPEED * delta)
	position = Vector3(pos.x, _ground_y, pos.y)
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, TURN_SPEED * delta))
	body.animate(delta, moved, moving)
	if dog != null:
		var heading := Vector2(sin(yaw), cos(yaw))
		var speed: float = profile.walk_speed if moving else 0.0
		dog.advance(delta, pos, heading, speed, _ground_y, hand_world())


## Weltposition der Hand, von der die Leine startet.
func hand_world() -> Vector3:
	var local: Vector3 = Vector3(CitizenParts.ARM_OFFSET_X, HAND_HEIGHT, 0.0)
	return position + Basis(Vector3.UP, rotation.y) * local * profile.height_scale


## Setzt die Node-Position aus Gehirnposition und Bodenhöhe.
func _apply_position() -> void:
	position = Vector3(brain.position.x, _ground_y, brain.position.y)


## Beim Abbau das Gehirn aufräumen, damit kein Referenzzyklus hängen bleibt.
func _exit_tree() -> void:
	_release_brain()


## free() auch außerhalb des Trees: NOTIFICATION_PREDELETE räumt das Gehirn.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_release_brain()


## Löst die Referenzen des Gehirns; mehrfach aufrufbar.
func _release_brain() -> void:
	if brain != null:
		brain.teardown()
		brain = null
