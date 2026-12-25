class_name HomeUseLook
extends RefCounted
## What a used piece looks like: a lamp switched on gets a warm light, a TV switched on a
## glowing picture, a radio switched on a small coloured glow. Nodes are added once and only
## shown or hidden afterwards. Also the point where a figure sits or lies on a piece.

const LIGHT := "NutzLicht"
const SCREEN := "NutzBild"
## Surfaces of a model that show a programme.
const PROGRAMME := "vx_bild_schirm_"
const LAMP_ENERGY := 1.6
const LAMP_RANGE := 5.5
const RADIO_ENERGY := 0.5
## A stove switched on: a small warm glow over the hob.
const HOB_ENERGY := 0.7
## Seat height above the piece's foot (m); beds a little higher.
const SEAT_Y := 0.0


## Shows piece [param node] with use [param use] switched [param on].
static func show(node: Node3D, use: String, on: bool, mood: Dictionary = {}) -> void:
	match use:
		"lampe":
			var color := HomeMood.color_of(str(mood.get("farbe", "warm")))
			var energy := LAMP_ENERGY * float(mood.get("hell", 70)) / 70.0
			_light(node, color, energy, LAMP_RANGE, on)
			_own_lights(node, on)
		"radio":
			_light(node, NeonPalette.NEON_PINK, RADIO_ENERGY, 1.5, on)
		"herd":
			_light(node, NeonPalette.NEON_ORANGE, HOB_ENERGY, 1.2, on)
		"fernseher":
			if HomeParts.part_of(node, teil_of(node), "bildschirm") == null:
				_screen(node, on)


## The lights a lamp brings from its model go out with it.
static func _own_lights(node: Node3D, on: bool) -> void:
	for n: Node in node.find_children("*", "OmniLight3D", true, false):
		if n.name != LIGHT:
			(n as OmniLight3D).visible = on


static func _light(node: Node3D, color: Color, energy: float, reach: float, on: bool) -> void:
	var l := node.get_node_or_null(LIGHT) as OmniLight3D
	if l == null:
		if not on:
			return
		l = OmniLight3D.new()
		l.name = LIGHT
		l.omni_range = reach
		l.shadow_enabled = false
		l.position = Vector3(0.0, _bulb(node), 0.0)
		node.add_child(l)
	l.light_color = color
	l.light_energy = energy
	l.visible = on


## Switches the programme on the model's own screen; false if it has none.
static func _programme(node: Node3D, on: bool) -> bool:
	var found := false
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.mesh.surface_get_material(s)
			if mat == null or not mat.resource_name.begins_with(PROGRAMME):
				continue
			found = true
			mi.set_surface_override_material(s, null if on else _dark())
	return found


static func _dark() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NIGHT_SKY
	mat.roughness = 0.3
	return mat


static func _screen(node: Node3D, on: bool) -> void:
	if _programme(node, on):
		return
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
## A lying figure: its middle above the mattress and its feet from the middle of the bed (m).
const LYING_BACK := 0.12
const LYING_FEET := 0.85
## Models without a [SeatPoint]: seat height (m) by the first word found in the piece id;
## [constant SEAT_DEFAULT] otherwise.
const SEAT_HEIGHTS: Array = [
	["barhocker", 0.74],
	["hocker", 0.46],
	["gaming", 0.5],
	["buerostuhl", 0.48],
	["stuhl", 0.47],
	["egg_pod", 0.45],
	["sessel", 0.43],
	["sofa", 0.43],
	["bank", 0.45],
]
const SEAT_DEFAULT := 0.45
## The knees reach this far (m) past the seat's front edge.
const KNEE_CLEAR := 0.06
## Sliding forward, the hips stay this far (m) behind the edge.
const HIPS_ON := 0.1
## The hips keep this far (m) from the back edge (the back rest).
const BACK_REST := 0.14
## ... and stay within this share of the half depth in front of the centre.
const SEAT_FRONT := 0.5
## Standing up puts the figure this far (m) in front of the piece's front edge.
const STAND_GAP := 0.35


## Pose of figure [param body] (an [Avatar]): `sitzen` sits on [param piece] with the hips on
## its seat, `schlafen` lies on its back on the bed, "" stands again.
static func pose(body: Node3D, kind: String, piece: Node3D) -> void:
	if body == null:
		return
	var avatar := body as Avatar
	var lying := kind == "schlafen"
	body.rotation = Vector3.ZERO
	body.position = Vector3.ZERO
	if lying:
		var turn := lying_turn(piece)
		body.basis = (Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -PI * 0.5)).scaled_local(
			body.scale
		)
		body.position = _lying_offset(piece, turn)
	elif kind == "sitzen" and avatar != null and piece != null:
		body.transform = seat_place(avatar, piece)
	if avatar != null and avatar.motion != null:
		avatar.motion.set_sitting(kind == "sitzen")


## Body offset (figure-local) of a figure lying on [param piece], its head at the head end.
static func _lying_offset(piece: Node3D, turn := 0.0) -> Vector3:
	if piece == null:
		return Vector3(0.0, 0.0, LYING_FEET)
	var at := SeatPoint.of(piece, teil_of(piece), SeatPoint.BED)
	if at == Vector3.INF:
		return Vector3(0.0, minf(_top(piece), LYING_LIFT), LYING_FEET)
	var feet := Vector3(0.0, LYING_BACK, LYING_FEET).rotated(Vector3.UP, turn)
	return Vector3(-at.x, at.y, -at.z) + feet


## Turn (rad) of a figure lying on [param piece] against the front of the bed.
static func lying_turn(piece: Node3D) -> float:
	return SeatPoint.turn(piece, teil_of(piece), SeatPoint.BED) if piece != null else 0.0


## Place of the body on a cushion at the origin whose front faces +z: the hips of the seated end
## pose are on it ([HouseSeats]).
static func sitting(avatar: Avatar) -> Transform3D:
	return _placed(avatar, Basis.IDENTITY, SitFit.offset(avatar, 0.0))


## Place of the body lying on its back, the feet towards +z, on a mattress whose middle is the
## origin.
static func lying(avatar: Avatar) -> Transform3D:
	var turn := Basis(Vector3.RIGHT, -PI * 0.5)
	return _placed(avatar, turn, Vector3(0.0, LYING_BACK, LYING_FEET))


## Place of the body (figure-local) with the hips of the seated end pose on the seat of
## [param piece]; the figure itself stands at the piece centre facing out. It slides forward
## until the knees clear the cushion; on a lounger it sits sideways.
static func seat_place(avatar: Avatar, piece: Node3D) -> Transform3D:
	var teil := teil_of(piece)
	var at := SeatPoint.of(piece, teil, SeatPoint.SEAT)
	if at == Vector3.INF:
		return _placed(avatar, Basis.IDENTITY, _table_offset(avatar, teil))
	var turn := Basis(Vector3.UP, SeatPoint.turn(piece, teil, SeatPoint.SEAT))
	var edge := SeatPoint.edge(piece, teil, at, turn * Vector3.FORWARD)
	if is_inf(edge):
		edge = SeatPoint.edge(piece, teil, at, turn * Vector3.LEFT)
		turn *= Basis(Vector3.UP, PI * 0.5)
	var slide := 0.0
	if not is_inf(edge):
		slide = clampf(
			edge + KNEE_CLEAR - SitFit.knee_reach(avatar), 0.0, maxf(edge - HIPS_ON, 0.0)
		)
	var seat := Vector3(-at.x, 0.0, -at.z)
	return _placed(avatar, turn, seat + turn * SitFit.offset(avatar, at.y, slide))


static func _placed(avatar: Avatar, turn: Basis, at: Vector3) -> Transform3D:
	return Transform3D(turn.scaled(avatar.scale), at)


## Offset for models without a seat point, from the height table and the footprint.
static func _table_offset(avatar: Avatar, teil: String) -> Vector3:
	# The figure faces the piece's front (-z), so its +z is the piece's -z: the front edge is
	# at +depth/2 here. The knees go just past it (the shins hang in front, not through the
	# cushion), but the hips never into the back rest.
	var half := HomeUseAim.footprint(teil).y * 0.5
	var hips_z := half + KNEE_CLEAR - SitFit.knee_reach(avatar)
	hips_z = clampf(hips_z, -half + BACK_REST, half * SEAT_FRONT)
	return SitFit.offset(avatar, seat_height(teil), hips_z)


## Seat height of catalogue piece [param teil] in m.
static func seat_height(teil: String) -> float:
	for pair: Array in SEAT_HEIGHTS:
		if teil.contains(str(pair[0])):
			return float(pair[1])
	return SEAT_DEFAULT


## Catalogue id of the piece node [param node] ("" if unknown).
static func teil_of(node: Node3D) -> String:
	return str((node.get_meta("piece", {}) as Dictionary).get("teil", ""))


## Global point where a figure sits or lies on piece [param node].
static func seat_point(node: Node3D) -> Vector3:
	return node.global_position + Vector3(0.0, SEAT_Y, 0.0)


## Global point in front of piece [param node] where a figure stands up to.
static func stand_point(node: Node3D) -> Vector3:
	var depth := HomeUseAim.footprint(teil_of(node)).y
	var xf := HomeUseAim.placement(node)
	return xf.origin - xf.basis.z.normalized() * (depth * 0.5 + STAND_GAP)


## Facing of a figure sitting or lying on piece [param node] (away from its back).
static func seat_yaw(node: Node3D) -> float:
	var back := HomeUseAim.placement(node).basis.z
	return atan2(back.x, back.z) + PI


static func _top(node: Node3D) -> float:
	return maxf(_box(node).end.y, 0.3)


## Height of the light in a lamp: under the shade of standing ones, low in hung ones.
static func _bulb(node: Node3D) -> float:
	if not HomeCeiling.is_hung(teil_of(node)):
		return _top(node) * 0.85
	var box := _box(node)
	return box.position.y + box.size.y * 0.15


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
