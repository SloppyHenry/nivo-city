class_name HomeUseAim
extends RefCounted
## Which piece of furniture the figure means ([HomeUse]): the distance to the piece's real
## footprint (width × depth from the catalogue, turned with the piece), not to its centre, and
## pieces in front of the figure win over those beside or behind it. So in a tight kitchen the
## fridge in front is chosen, not the stove at the elbow, and a long sofa is reachable along
## its whole length.

## Extra distance (m) for a piece straight behind the figure; beside it half of that.
const FACING_BIAS := 0.5
## Things at home with their own F (car picture, pet notice), each with its reach as meta.
const RIVALS := &"home_rivals"
const RIVAL_REACH := &"reach"
## Footprint for pieces missing from the catalogue (m).
const DEFAULT_SIZE := Vector2(0.6, 0.6)

static var _sizes: Dictionary = {}
static var _heights: Dictionary = {}


## Width and depth of catalogue piece [param teil] in m.
static func footprint(teil: String) -> Vector2:
	if _sizes.is_empty():
		for d: Dictionary in HomeRules.catalog().get("moebel", []):
			_sizes[str(d.get("id", ""))] = Vector2(
				float(d.get("breite", DEFAULT_SIZE.x)), float(d.get("tiefe", DEFAULT_SIZE.y))
			)
			_heights[str(d.get("id", ""))] = float(d.get("hoehe", 1.0))
	return _sizes.get(teil, DEFAULT_SIZE)


## Height of catalogue piece [param teil] in m.
static func height(teil: String) -> float:
	footprint(teil)
	return _heights.get(teil, 1.0)


## Distance (m, xz) from [param at] to the footprint [param size] of [param node].
static func edge_distance(at: Vector3, node: Node3D, size: Vector2) -> float:
	var local := placement(node).affine_inverse() * at
	var half := size * 0.5
	var dx := maxf(0.0, absf(local.x) - half.x)
	var dz := maxf(0.0, absf(local.z) - half.y)
	return Vector2(dx, dz).length()


## Lower is better: edge distance (a lamp overhead comes later) plus the facing bias for
## [param yaw] (NAN: no bias).
static func score(at: Vector3, yaw: float, node: Node3D, size: Vector2) -> float:
	var d := edge_distance(at, node, size)
	if HomeCeiling.drop(node) > 0.0:
		d += HomeCeiling.LATER
	if is_nan(yaw):
		return d
	var centre := placement(node).origin
	var to := Vector2(centre.x - at.x, centre.z - at.z)
	if to.length_squared() < 0.0001:
		return d
	var facing := Vector2(sin(yaw), cos(yaw))
	return d + FACING_BIAS * 0.5 * (1.0 - facing.dot(to.normalized()))


## Lets [param node] take part in the choice of what F means, within [param reach] m.
static func add_rival(node: Node3D, reach: float) -> void:
	node.set_meta(RIVAL_REACH, reach)
	node.add_to_group(RIVALS)


## Does a figure at [param at] facing [param yaw] rather look at one of [param rivals]
## (`[[place, reach]]`) than at [param mine]?
static func outdone(at: Vector3, yaw: float, mine: Vector3, rivals: Array) -> bool:
	var own := _aside(at, yaw, mine)
	for r: Array in rivals:
		var to := (r[0] as Vector3) - at
		if Vector2(to.x, to.z).length() <= float(r[1]) and _aside(at, yaw, r[0]) < own:
			return true
	return false


## Must piece [param t] ([method HomeUse.nearest]) wait, as figure [param av] rather looks at
## something else with its own F? At the door only the light switch beside it can be meant.
static func waits(home: InteriorHome, av: AvatarController, t: Dictionary) -> bool:
	var others := rivals(home.get_tree())
	if home.door_gap(av.position) <= InteriorHome.DOOR_REACH:
		if str(t["uid"]) != HomeLights.DOOR:
			return true
		others.append([home.room().to_global(home.room().door_point()), InteriorHome.DOOR_REACH])
	return outdone(av.global_position, av.yaw, (t["node"] as Node3D).global_position, others)


## Everything in the tree with its own F: `[[place, reach]]`.
static func rivals(tree: SceneTree) -> Array:
	var out: Array = []
	for n: Node in tree.get_nodes_in_group(RIVALS):
		if n is Node3D and not n.is_queued_for_deletion():
			out.append([(n as Node3D).global_position, float(n.get_meta(RIVAL_REACH, 0.0))])
	return out


## Angle (rad, on the floor plan) between the facing [param yaw] and [param to].
static func _aside(at: Vector3, yaw: float, to: Vector3) -> float:
	return absf(angle_difference(yaw, atan2(to.x - at.x, to.z - at.z)))


## Placement in the world (outside a tree: the local one, for tests).
static func placement(node: Node3D) -> Transform3D:
	return node.global_transform if node.is_inside_tree() else node.transform


## A soft amber ring on the floor around the piece the prompt means (hidden: no target).
static func marker() -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.48
	ring.outer_radius = 0.5
	ring.rings = 32
	ring.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(NeonPalette.WINDOW_WARM, 0.55)
	mat.no_depth_test = false
	ring.material = mat
	var out := MeshInstance3D.new()
	out.name = "NutzZiel"
	out.mesh = ring
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.top_level = true
	out.visible = false
	return out


## Puts [param ring] around [param node] with footprint [param size]; null hides it.
static func show_marker(ring: MeshInstance3D, node: Node3D, size: Vector2) -> void:
	ring.visible = node != null
	if node == null:
		return
	var spread := size + Vector2(0.25, 0.25)
	var basis := Basis(Vector3.UP, node.global_rotation.y).scaled(Vector3(spread.x, 1.0, spread.y))
	ring.global_transform = Transform3D(
		basis, node.global_position + Vector3(0.0, 0.02 - HomeCeiling.drop(node), 0.0)
	)
