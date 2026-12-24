class_name HomeBath
extends RefCounted
## Taking a shower or a bath at home ([HomeUse]): where the figure stands or lies and the steam
## over the warm water. The water itself is a control of the piece ([HomeParts]).

const SHOWER := "duschen"
const BATH := "baden"
const USES: Array[String] = [SHOWER, BATH]
## The figure lies back like on a sun lounger; the lounger's top is this high (m) in the clip.
const CLIP := "sonnenliege-loop"
const CLIP_HEIGHT := 0.36
## Middle of the clip's body from the figure's origin towards the feet (m).
const CLIP_FORWARD := 0.0
const STEAM := "Wasserdampf"
const STEAM_PUFFS := 14
const STEAM_LIFE := 2.6


## Global place and yaw of a figure in piece [param node]: `[Vector3, float]`.
static func spot(node: Node3D, kind: String) -> Array:
	var xf := HomeUseAim.placement(node)
	var at := _local(node, kind)
	var out := xf.basis.z.normalized() * (-1.0)
	var yaw := atan2(out.x, out.z)
	if kind == BATH and _lengthwise(node) == Vector3.RIGHT:
		yaw += PI * 0.5
	return [xf * at, yaw]


## Pose of [param avatar] in the shower or tub.
static func pose(avatar: Avatar, kind: String) -> void:
	if avatar == null or avatar.motion == null:
		return
	avatar.rotation = Vector3.ZERO
	avatar.position = Vector3.ZERO
	if kind != BATH or avatar.player == null:
		return
	var clip := NightClips.ensure(avatar.player, CLIP)
	if clip != &"":
		avatar.motion.hold(clip)
		avatar.position = Vector3(0.0, -CLIP_HEIGHT, CLIP_FORWARD)


static func _local(node: Node3D, kind: String) -> Vector3:
	var extras := _extras(node)
	if kind == SHOWER:
		var raw: Variant = JSON.parse_string(str(extras.get("steh_json", "")))
		if raw is Array and (raw as Array).size() >= 3:
			return Vector3(float(raw[0]), float(raw[2]), -float(raw[1]))
		return Vector3.ZERO
	var plan: Variant = JSON.parse_string(str(extras.get("zubehoer_json", "")))
	var at := Vector3(0.0, 0.1, 0.0)
	if plan is Dictionary:
		var places: Dictionary = (plan as Dictionary).get("plaetze", {})
		var bed: Array = places.get("becken", [0.0, 0.0, 0.1])
		at.y = float(bed[2])
	return at


static func _extras(node: Node3D) -> Dictionary:
	var teil := HomeUseLook.teil_of(node)
	var body := node.find_child(teil, true, false)
	return body.get_meta("extras", {}) if body != null else node.get_meta("extras", {})


## Long side of the tub.
static func _lengthwise(node: Node3D) -> Vector3:
	var size := HomeUseAim.footprint(HomeUseLook.teil_of(node))
	return Vector3.RIGHT if size.x > size.y * 1.3 else Vector3.BACK


## Steam over piece [param node] while its warm water runs or stands.
static func steam(node: Node3D, use: String, on: bool) -> void:
	var cloud := node.get_node_or_null(STEAM) as CPUParticles3D
	if cloud == null:
		if not on or not use in USES:
			return
		cloud = _cloud(use)
		node.add_child(cloud)
	cloud.emitting = on


static func _cloud(use: String) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(NeonPalette.MOON, 0.16)
	mat.albedo_texture = _puff()
	quad.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	fade.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fade.add_point(0.35, Color.WHITE)
	var out := CPUParticles3D.new()
	out.name = STEAM
	out.mesh = quad
	out.amount = STEAM_PUFFS
	out.lifetime = STEAM_LIFE
	out.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	out.emission_box_extents = Vector3(0.25, 0.05, 0.25)
	out.direction = Vector3.UP
	out.gravity = Vector3.ZERO
	out.initial_velocity_min = 0.12
	out.initial_velocity_max = 0.25
	out.scale_amount_min = 0.7
	out.scale_amount_max = 1.5
	out.color_ramp = fade
	out.position.y = 0.9 if use == SHOWER else 0.5
	return out


static func _puff() -> GradientTexture2D:
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var out := GradientTexture2D.new()
	out.gradient = soft
	out.width = 32
	out.height = 32
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.5)
	out.fill_to = Vector2(0.5, 0.0)
	return out
