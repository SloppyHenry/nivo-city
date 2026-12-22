class_name Vehicle
extends Node3D
## An AI car: connects the driving logic ([VehicleDriver], RefCounted)
## with the body from the Blender GLB ([VehicleModels]) as children: a near and a
## far LOD mesh. Wheels are drawn by [VehicleWheels]; [member wheel_spin] rolls them.

## The driver of this car (logic, not a node).
var driver: VehicleDriver
## The visible body as children: [member body] is the far LOD that fades out at
## [constant VisibilityFade.CAR_END], [member body_near] the detailed near LOD.
var body: MeshInstance3D
var body_near: MeshInstance3D
## Articulated bus: the rear section and its bend in radians (yaw sign), else null.
var body_rear: MeshInstance3D = null
var bend: float = 0.0
var _rear_yaw: float = NAN
var _bent_from := Vector2.INF
## Car type and its model data (null on the server without visuals).
var typ: StringName = &""
var model: VehicleModels.Model = null
## Wheel roll angle in radians (advanced by the distance driven).
var wheel_spin: float = 0.0
## Front wheel turn in radians, yaw sign (from the Rust sim, [code]steer::steer_angle[/code]).
var steer_angle: float = 0.0
## Lean of the body on its springs (rotation.x, rotation.z), part of the node's rotation.
var lean := Vector2.ZERO
## Position at the last roll step (xz).
var _rolled_from := Vector2.INF
var _rolled_yaw: float = 0.0
## How wrecked the car is, 0 to 1 ([method show_damage]).
var damage: float = 0.0
## Die Karosseriefarbe dieses Autos.
var color: Color

## Drawn road surface; without it the car stands at lane height.
var road: RoadHeight = null
## Position at the last posing (xz, heading) and state of the road surface.
var _posed := Vector3.INF
var _road_stamp := -1

## Only after this much travel (m or rad) is it posed anew.
const REPOSE := 0.12
## A longer way in one frame (m) is a jump, not rolling; below the shorter one no steering.
const ROLL_JUMP := 8.0
const ROLL_MIN := 0.01
## Steering read from the driven curve: wheelbase (m), limit (rad), easing per frame.
const STEER_BASE := 2.7
const STEER_MAX := 0.6
const STEER_EASE := 0.15


## Stores driver and colour, builds the body as a child and sets the pose.
## [param with_body] false: position only, no body (server without visuals).
func setup(
	p_driver: VehicleDriver,
	p_color: Color,
	p_road: RoadHeight = null,
	with_body: bool = true,
	p_typ: StringName = VehicleModels.AI_TYPES[0],
) -> void:
	driver = p_driver
	road = p_road
	color = p_color
	typ = p_typ
	if not with_body:
		apply_pose()
		return
	model = VehicleModels.model(typ)
	var paint := VehicleParts.paint_of(p_color)
	body_near = _part(model.body_near, paint)
	body_near.name = "BodyNear"
	body_near.visibility_range_end = model.far_from_m
	body = _part(model.body_far, paint)
	body.name = "Body"
	VisibilityFade.apply(body, VisibilityFade.CAR_END, VisibilityFade.CAR_FADE)
	body.visibility_range_begin = model.far_from_m
	if model.body_rear != null:
		body_rear = _part(model.body_rear, paint)
		body_rear.name = "BodyRear"
		body_rear.visibility_range_end = model.far_from_m
		SnowCarCap.attach(body_rear, model.body_rear, model.far_from_m)
	SnowCarCap.attach(self, model.body_near, model.far_from_m)
	apply_pose()


## One LOD mesh with the paint as instance colour.
func _part(mesh: ArrayMesh, paint: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter(&"lack_farbe", paint)
	SnowShelter.skip(mi)
	add_child(mi)
	return mi


## Shows damage and dents from [param st] at [param k] (see [code]Damage::values[/code]).
func show_damage(st: PackedFloat32Array, k: int) -> void:
	if is_equal_approx(st[k], damage):
		return
	damage = st[k]
	for mi: MeshInstance3D in [body, body_near, body_rear]:
		if mi == null:
			continue
		mi.set_instance_shader_parameter(&"schaden", damage)
		for d: int in 3:
			var at := k + 1 + d * 3
			var dent := Vector3(st[at], st[at + 1], st[at + 2])
			mi.set_instance_shader_parameter(StringName("delle_%d" % (d + 1)), dent)


## Half the car length in m (4 m car without a model).
func half_length() -> float:
	return 0.5 * (model.laenge_m if model != null else 2.0 * VehicleLights.HALF_CAR_LENGTH)


## Collision boxes as Vector3(x, z, yaw), each one [constant CarBoxHit.HALF] car: a bus
## is covered by several along its length, the rear section turned by [member bend].
func hit_boxes() -> Array[Vector3]:
	var yaw := rotation.y
	var at := Vector2(position.x, position.z)
	var out: Array[Vector3] = []
	var length := 2.0 * half_length()
	var n := maxi(1, ceili(length / (2.0 * CarBoxHit.HALF.y)))
	for k: int in n:
		var z := (0.5 - (float(k) + 0.5) / float(n)) * length
		var local := Vector3(0.0, 0.0, z)
		var turn := yaw
		if body_rear != null and z < model.gelenk.z:
			local = BusModels.bent(Transform3D(Basis.IDENTITY, local), model.gelenk, bend).origin
			turn += bend
		var p := at + _ground(local, yaw)
		out.append(Vector3(p.x, p.y, turn))
	return out


## [param local] in the car frame turned by [param yaw] onto the xz plane.
static func _ground(local: Vector3, yaw: float) -> Vector2:
	var w := Basis(Vector3.UP, yaw) * local
	return Vector2(w.x, w.z)


## Heading of the rear end (rear section of an articulated bus, else the car).
func tail_heading() -> Vector2:
	var h: Vector2 = driver.display_heading()
	return h.rotated(-bend) if body_rear != null else h


## Origin for the tail light: [method tail_heading] times [method half_length] behind it
## is the rear end, also when the rear section is bent.
func tail_origin() -> Vector3:
	var xf := global_transform if is_inside_tree() else transform
	if body_rear == null:
		return xf.origin
	var joint := xf * model.gelenk
	var h := tail_heading()
	return joint - Vector3(h.x, 0.0, h.y) * model.gelenk.z


## Progress: driving logic with the frame time, then take over the pose.
func advance(delta: float, lead_gap: float) -> void:
	driver.update(delta, lead_gap)
	apply_pose()
	roll()
	follow_rear()


## Articulated bus: drags the rear section behind the front by the distance driven.
func follow_rear() -> void:
	if body_rear == null:
		return
	var p := Vector2(position.x, position.z)
	var moved := 0.0 if _bent_from.x == INF else p.distance_to(_bent_from)
	_bent_from = p
	if is_nan(_rear_yaw):
		_rear_yaw = rotation.y
	_rear_yaw = BusModels.follow(_rear_yaw, rotation.y, moved, model.rear_len)
	bend = wrapf(_rear_yaw - rotation.y, -PI, PI)
	body_rear.transform = BusModels.bent(Transform3D.IDENTITY, model.gelenk, bend)


## Frame of the wheels: the car without the lean of its body, so they stay on the road.
func wheel_frame() -> Transform3D:
	var xf := global_transform if is_inside_tree() else transform
	if lean != Vector2.ZERO:
		var flat := Basis.from_euler(rotation - Vector3(lean.x, 0.0, lean.y))
		xf.basis = xf.basis * basis.inverse() * flat
	return xf


## Wheel roll from the way the node moved since the last frame, backwards when reversing.
## Every path that poses the node calls it: GDScript, Rust and mirrored traffic. With
## [param steer] the front wheels follow the driven curve (the server sends no steering).
func roll(steer := false) -> void:
	if model == null:
		return
	var p := Vector2(position.x, position.z)
	var way := p - _rolled_from
	var turned := angle_difference(_rolled_yaw, rotation.y)
	var known := _rolled_from.x != INF
	_rolled_from = p
	_rolled_yaw = rotation.y
	if not known or way.length() > ROLL_JUMP:
		return
	var moved := way.dot(Vector2(sin(rotation.y), cos(rotation.y)))
	wheel_spin = fmod(wheel_spin + moved / model.radius(), TAU)
	if steer and absf(moved) > ROLL_MIN:
		var angle := clampf(atan(STEER_BASE * turned / moved), -STEER_MAX, STEER_MAX)
		steer_angle = lerpf(steer_angle, angle, STEER_EASE)


## Transfers driver position and heading to the node and poses the car on the road surface.
func apply_pose() -> void:
	var h: Vector2 = driver.display_heading()
	place(driver.position(), atan2(h.x, h.y), driver.height())


## Poses the car at [param p] (xz) facing [param yaw] on the road surface; [param lane]
## is the lane height (also for guests who get the state from the server).
func place(p: Vector2, yaw: float, lane: float) -> void:
	position.x = p.x
	position.z = p.y
	rotation.y = yaw
	if road == null:
		position.y = lane
		return
	var now := Vector3(p.x, p.y, yaw)
	if _posed.distance_to(now) < REPOSE and road.stamp() == _road_stamp:
		return
	_posed = now
	_road_stamp = road.stamp()
	var pose := CarPose.solve(road, p, yaw, lane, lane + StreetMesher.Y_OFFSET)
	position.y = pose.x
	rotation = Vector3(pose.y, yaw, pose.z)


## Wheels leave tracks in the snow ([SnowTrails]).
func _enter_tree() -> void:
	add_to_group(SnowTrails.CARS)
