class_name AvatarWaterFrame
extends RefCounted
## Everything the water does to the figure after its step: the help out when stuck, the list
## of bodies in the water, the swimming pose, the camera above or below the surface.

## The head is this high above the feet (under water as a whole below this).
const HEAD := 1.7
## Gap of the camera to the surface (no shaking right at it).
const SURFACE_GAP := 0.3
## Swimming the camera looks down at least this steeply (rad, see [member OrbitCamera.pitch]),
## so the strokes at the surface are seen and not only the head.
const SWIM_PITCH := -0.42
## How quickly it tilts there (1/s).
const PITCH_RATE := 3.0
## In the water the camera keeps this far above bed and banks (m), looked at every so far.
const GROUND_GAP := 0.25
const CLIP_STEP := 0.2
## A figure that hit the water very hard looks dazed this long (s).
const DAZED_S := 5.0


## Swim keys of this frame: {"down", "up", "jump"}; none while the mouse is [param blocked].
static func keys(blocked: bool) -> Dictionary:
	if blocked:
		return {}
	return {
		"down": Input.is_action_pressed("swim_dive"),
		"up": Input.is_action_pressed("jump"),
		"jump": Input.is_action_just_pressed("jump"),
	}


## After [method AvatarController.step]: [param moved] m this frame, [param dir] the wish.
static func run(c: AvatarController, delta: float, dir: Vector2, moved: float) -> void:
	var swim := c.swim
	var spot: Variant = swim.watch(
		moved, dir, bool(c.swim_keys.get("up", false)), c.position, delta
	)
	if spot is Vector3:
		var p: Vector3 = spot
		c.place(Vector2(p.x, p.z), c.yaw)
	_impact(c)
	var w := swim.water
	var feet_depth := w.immersion(c.position.y) if swim.in_water() else 0.0
	var under := swim.posture == AvatarSwim.Posture.DIVE and c.position.y + HEAD < w.level
	var vel := Vector3.ZERO
	if delta > 0.0:
		vel = (c.position - c.last_position) / delta
	WaterQuery.bodies.report(c, c.position, vel, feet_depth, w.level, under)
	swim.scooter = c.body != null and c.body.motion.water_tool == DiveGear.SCOOTER
	if c.body != null:
		# Drifting along is not swimming: without a wish the figure treads water.
		var speed := Vector2(vel.x, vel.z).length() if dir.length() > 0.1 else 0.0
		var climbing := swim.is_climbing()
		c.pose.update(c.body.motion, swim.posture, speed, w.depth, climbing, delta)
		WaterQuery.bodies.stroke(c, c.rotation.y, c.pose.strokes)
		var floats := swim.posture == AvatarSwim.Posture.SWIM and not climbing
		var level := w.level if swim.is_swimming() and not climbing else NAN
		c.pose.bob.show_on(c.body, c.position, c.rotation.y, level, floats, delta)
		if c.body.footsteps != null:
			c.body.footsteps.process_mode = (
				Node.PROCESS_MODE_DISABLED if swim.is_swimming() else Node.PROCESS_MODE_INHERIT
			)
	_camera(c, delta)


## Start and impact of a fall: the jump ends, rumble, and from very high up a dazed face.
static func _impact(c: AvatarController) -> void:
	var hit := c.swim.fall.hit
	if c.swim.fall.began:  # a jump under way ends, the fall goes on from its height
		c.swim.fall.began = false
		c.jump.stop()
		if c.body != null:
			c.body.motion.land()
			c.body.position.y = 0.0
	if hit <= 0.0:
		return
	PadRumble.pulse(0.2, clampf(hit / 14.0, 0.1, 0.9), 0.2)
	if c.swim.fall.dazed() and c.body != null and c.body.face != null:
		c.body.face.flash("verwirrt", DAZED_S)


## Clip for [method OrbitCamera.follow]: the rooms' ([member AvatarController.camera_clip], in
## the game always set) and in the water bed and banks as well.
static func camera_clip(c: AvatarController) -> Callable:
	if not c.swim.in_water():
		return c.camera_clip
	return _clip_both.bind(c.camera.ceiling_y, c.camera_clip)


static func _clip_both(pivot: Vector3, at: Vector3, ceiling: float, rooms: Callable) -> Vector3:
	var free := clip_to_water(pivot, at, ceiling)
	return rooms.call(pivot, free) if rooms.is_valid() else free


## Last point from [param pivot] towards [param at] above bed, bank and quay: diving next to a
## wall the camera must not end up in the ground behind it. The camera is pressed below
## [param ceiling] afterwards ([member OrbitCamera.ceiling_y]), so that height counts; with
## such a ceiling it also stays in the water (dry gap between river and wall).
static func clip_to_water(pivot: Vector3, at: Vector3, ceiling: float) -> Vector3:
	var steps := maxi(ceili(pivot.distance_to(at) / CLIP_STEP), 1)
	var pts := PackedVector2Array()
	for i: int in range(1, steps + 1):
		var p := pivot.lerp(at, float(i) / steps)
		pts.append(Vector2(p.x, p.z))
	var s := WaterQuery.at_many(pts)
	for i: int in s.size() / WaterQuery.STRIDE:
		var y := minf(lerpf(pivot.y, at.y, float(i + 1) / steps), ceiling)
		var dry := ceiling != INF and is_nan(s[i * WaterQuery.STRIDE])
		if dry or y < s[i * WaterQuery.STRIDE + 1] + GROUND_GAP:
			return pivot.lerp(at, float(i) / steps)
	return at


## Swimming the camera stays above the surface, diving below it; on land it follows the terrain.
static func _camera(c: AvatarController, delta: float) -> void:
	var cam := c.camera
	if cam == null:
		return
	var w := c.swim.water
	match c.swim.posture:
		AvatarSwim.Posture.FALL, AvatarSwim.Posture.HEADER:
			cam.ground = Callable()
			cam.floor_y = w.level + SURFACE_GAP - OrbitCamera.MIN_HEIGHT if w.wet() else -INF
			cam.ceiling_y = INF
		AvatarSwim.Posture.SWIM, AvatarSwim.Posture.WADE:
			cam.ground = Callable()
			cam.floor_y = w.level + SURFACE_GAP - OrbitCamera.MIN_HEIGHT
			cam.ceiling_y = INF
			if c.swim.posture == AvatarSwim.Posture.SWIM and cam.pitch > SWIM_PITCH:
				cam.pitch = lerpf(cam.pitch, SWIM_PITCH, 1.0 - exp(-PITCH_RATE * delta))
		AvatarSwim.Posture.DIVE:
			cam.ground = Callable()
			cam.floor_y = w.bed
			cam.ceiling_y = w.level - SURFACE_GAP
		_:
			var outdoor := c.ground.is_valid() and not cam.enclosed and not c._indoors(c.position)
			cam.ground = c.ground if outdoor else Callable()
			cam.floor_y = -INF if outdoor else (0.0 if c.position.y >= 0.0 else c.position.y)
			cam.ceiling_y = INF
