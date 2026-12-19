class_name HomeUseLook
extends RefCounted
## What a used piece looks like: a lamp switched on gets a warm light, a TV switched on a
## glowing picture, a radio switched on a small coloured glow. Nodes are added once and only
## shown or hidden afterwards. Also the point where a figure sits or lies on a piece.

const LIGHT := "NutzLicht"
const SCREEN := "NutzBild"
const LAMP_ENERGY := 1.6
const LAMP_RANGE := 5.5
const RADIO_ENERGY := 0.5
## Seat height above the piece's foot (m); beds a little higher.
const SEAT_Y := 0.0


## Shows piece [param node] with use [param use] switched [param on].
static func show(node: Node3D, use: String, on: bool, mood: Dictionary = {}) -> void:
	match use:
		"lampe":
			var color := HomeMood.color_of(str(mood.get("farbe", "warm")))
			var energy := LAMP_ENERGY * float(mood.get("hell", 70)) / 70.0
			_light(node, color, energy, LAMP_RANGE, on)
		"radio":
			_light(node, NeonPalette.NEON_PINK, RADIO_ENERGY, 1.5, on)
		"fernseher":
			_screen(node, on)


static func _light(node: Node3D, color: Color, energy: float, reach: float, on: bool) -> void:
	var l := node.get_node_or_null(LIGHT) as OmniLight3D
	if l == null:
		if not on:
			return
		l = OmniLight3D.new()
		l.name = LIGHT
		l.omni_range = reach
		l.shadow_enabled = false
		l.position = Vector3(0.0, _top(node) * 0.85, 0.0)
		node.add_child(l)
	l.light_color = color
	l.light_energy = energy
	l.visible = on


static func _screen(node: Node3D, on: bool) -> void:
	var q := node.get_node_or_null(SCREEN) as MeshInstance3D
	if q == null:
		if not on:
			return
		var box := _box(node)
		var quad := QuadMesh.new()
		quad.size = Vector2(box.size.x * 0.86, box.size.y * 0.62)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = NeonPalette.NEON_CYAN
		mat.emission_enabled = true
		mat.emission = NeonPalette.NEON_CYAN
		mat.emission_energy_multiplier = 2.2
		quad.material = mat
		q = MeshInstance3D.new()
		q.name = SCREEN
		q.mesh = quad
		q.position = Vector3(box.get_center().x, box.get_center().y, box.end.z + 0.012)
		node.add_child(q)
	q.visible = on


## Lying on the back on a bed: lifted onto the mattress.
const LYING_LIFT := 0.62


## Pose of figure [param body] (an [Avatar]): `sitzen` sits, `schlafen` lies on its back
## on the bed [param piece], "" stands again.
static func pose(body: Node3D, kind: String, piece: Node3D) -> void:
	if body == null:
		return
	var avatar := body as Avatar
	if avatar != null and avatar.motion != null:
		avatar.motion.set_sitting(kind == "sitzen")
	var lying := kind == "schlafen"
	body.rotation.x = -PI * 0.5 if lying else 0.0
	body.position.y = (minf(_top(piece), LYING_LIFT) if lying and piece != null else 0.0)
	body.position.z = 0.85 if lying else 0.0


## Global point where a figure sits or lies on piece [param node].
static func seat_point(node: Node3D) -> Vector3:
	return node.global_position + Vector3(0.0, SEAT_Y, 0.0)


## Facing of a figure sitting or lying on piece [param node] (away from its back).
static func seat_yaw(node: Node3D) -> float:
	return node.global_rotation.y + PI


static func _top(node: Node3D) -> float:
	return maxf(_box(node).end.y, 0.3)


## Local bounds of the piece's meshes.
static func _box(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.name == SCREEN:
			continue
		var local := node.global_transform.affine_inverse() * mi.global_transform
		var b := local * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box if not first else AABB(Vector3(-0.4, 0.0, -0.1), Vector3(0.8, 0.8, 0.2))
