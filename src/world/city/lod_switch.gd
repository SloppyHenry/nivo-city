@tool
class_name LodSwitch
extends Node
## Switches building stacks between near and far with hysteresis: up to [constant HYSTERESIS] before
## the limit it stays "near", only that far beyond it becomes "far"; in between the old
## state applies. So nothing flips back and forth while driving. Both halves of a stack have
## the same center, so exactly one is always visible (Godot's visibility range
## margins left gaps in the transition band).

const HYSTERESIS := 15.0
## Check again once the camera has moved this far (m).
const STEP := 3.0
## Models reaching further than this from their origin (m) switch by the distance to their ends.
const LONG_M := 60.0
const META_FAR := &"lod_far"

## Someone looks at the city from here instead of from the player's camera, which is then far
## away below the map (windows of the own apartment); INF = the player's camera counts.
static var watch_from := Vector3.INF

## Builds near stages only around the camera; null: all stand.
var stages: NearStages = null
var _nodes: Array[Node3D] = []
var _centers: PackedVector3Array = []
var _limits: PackedFloat32Array = []
## Inner limit of a band node ([method add_band]), -1 for near and far halves.
var _inner: PackedFloat32Array = []
var _fresh: Array[int] = []
var _last := Vector3.INF
var _locked_far := false


## Registers [node]: [param far] = far half, limit [param limit] around [param center].
func add(node: Node3D, center: Vector3, limit: float, far: bool) -> void:
	node.set_meta(META_FAR, far)
	_fresh.append(_nodes.size())
	_nodes.append(node)
	_centers.append(center)
	_limits.append(limit)
	_inner.append(-1.0)


## Registers a mid stage [param node]: shown between [param inner] and [param outer]
## around [param center], with the same hysteresis as near and far halves.
func add_band(node: Node3D, center: Vector3, inner: float, outer: float) -> void:
	add(node, center, outer, false)
	_inner[-1] = inner


## The nodes [param near] were just built for [param far] (null: none), which stood alone. They
## share its state inside the hysteresis band, so exactly one half shows.
func joined(far: Node3D, near: Array[Node3D]) -> void:
	if far == null or not far.has_meta(NearStages.META_ALONE):
		return
	far.remove_meta(NearStages.META_ALONE)
	if not far.has_meta(&"lod_is_far"):
		_last = Vector3.INF
		return
	var is_far: bool = far.get_meta(&"lod_is_far")
	far.visible = is_far
	for node: Node3D in near:
		node.set_meta(&"lod_is_far", is_far)
		# The mid stage sides with the full model, else both hide just before the inner limit.
		node.set_meta(&"lod_past_inner", is_far)


## Hangs [param mesh] as far half under [param root] (islands) and registers it.
func add_far_mesh(root: Node3D, label: String, mesh: Mesh, center: Vector3, limit: float) -> void:
	var far := MeshInstance3D.new()
	far.name = label
	far.mesh = mesh
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(far)
	add(far, center, limit, true)


## true = show the far half; [param was_far] applies inside the hysteresis band.
static func wants_far(distance: float, limit: float, was_far: bool) -> bool:
	if distance > limit + HYSTERESIS:
		return true
	if distance < limit - HYSTERESIS:
		return false
	return was_far


## Locks all stacks to the far stage (e.g. map editor, avoiding near/far popping while flying).
func lock_far(on: bool) -> void:
	if _locked_far == on:
		return
	_locked_far = on
	if on:
		force(true)
	else:
		_last = Vector3.INF


## Shows the far ([param far]) or near half everywhere, until the next [method update]
## after a camera move (image comparison).
func force(far: bool) -> void:
	for i: int in _nodes.size():
		if is_instance_valid(_nodes[i]):
			_nodes[i].visible = _inner[i] < 0.0 and _nodes[i].get_meta(META_FAR) == far
	_fresh.clear()
	_last = Vector3.INF


## Center of a stack from its placements.
static func center_of(xfs: Array[Transform3D]) -> Vector3:
	var sum := Vector3.ZERO
	for x: Transform3D in xfs:
		sum += x.origin
	return sum / maxi(xfs.size(), 1)


## Largest distance of the placements [param xfs] from [param center] (ground plane).
## A shared stack switches by its center, so its limit must grow by this radius,
## otherwise instances at the cell edge stay coarse right in front of the camera.
static func radius_of(xfs: Array[Transform3D], center: Vector3) -> float:
	var r := 0.0
	for x: Transform3D in xfs:
		r = maxf(r, Vector2(x.origin.x - center.x, x.origin.z - center.z).length())
	return r


## How far the ends of a very long model with the box [param box] (cable car, bridges) lie from its
## origin, 0 for all others: at its ends one would otherwise see the coarse half right up close.
static func long_reach(box: AABB) -> float:
	var x := maxf(absf(box.position.x), absf(box.end.x))
	var reach := maxf(x, maxf(absf(box.position.z), absf(box.end.z)))
	return reach if reach > LONG_M else 0.0


## Drops all registered nodes (used before rebuilding editor preview).
func clear() -> void:
	_nodes.clear()
	_centers.clear()
	_limits.clear()
	_inner.clear()
	_fresh.clear()
	_last = Vector3.INF


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _locked_far and stages != null:
		stages.update(Vector3.INF)
	var eye := eye_of(self)
	if eye != Vector3.INF:
		update(eye)


## Where somebody looks at the city from, INF without a camera.
static func eye_of(node: Node) -> Vector3:
	var cam := node.get_viewport().get_camera_3d()
	return eye_for(Vector3.INF if cam == null else cam.global_position)


## [member watch_from] counts only while the camera at [param cam] really is down in an
## apartment: a camera over the city (map editor, photo) needs the houses around itself.
static func eye_for(cam: Vector3) -> Vector3:
	var outside := cam != Vector3.INF and cam.y > InteriorStreamer.INSTANCE_Y * 0.5
	return cam if outside or watch_from == Vector3.INF else watch_from


## Adapts all stacks to camera position [param eye]; new ones at once, others only after [constant STEP].
func update(eye: Vector3) -> void:
	if stages != null and not _locked_far:
		stages.update(eye)
	for i: int in _fresh:
		_apply(i, eye, true)
	_fresh.clear()
	if eye.distance_to(_last) < STEP:
		return
	_last = eye
	var dead := false
	for i: int in _nodes.size():
		if is_instance_valid(_nodes[i]):
			_apply(i, eye, false)
		else:
			dead = true
	if dead:
		_compact()


func _apply(i: int, eye: Vector3, initial: bool) -> void:
	if not is_instance_valid(_nodes[i]):
		return
	var node := _nodes[i]
	var far: bool = node.get_meta(META_FAR)
	if _locked_far:
		node.visible = _inner[i] < 0.0 and far
		return
	var d := eye.distance_to(_centers[i])
	# The mid stage begins where the full model ends, so only these two limits know a close house.
	var beyond := d - _limits[i]
	if _inner[i] < 0.0:
		beyond = NearDetail.beyond(node, eye, beyond)
	var now_far := beyond > 0.0
	if not initial or node.has_meta(&"lod_is_far"):
		now_far = wants_far(beyond, 0.0, node.get_meta(&"lod_is_far", now_far))
	node.set_meta(&"lod_is_far", now_far)
	node.visible = now_far == far or node.has_meta(NearStages.META_ALONE)
	if _inner[i] >= 0.0:
		beyond = NearDetail.beyond(node, eye, d - _inner[i])
		var past := beyond > 0.0
		if not initial or node.has_meta(&"lod_past_inner"):
			past = wants_far(beyond, 0.0, node.get_meta(&"lod_past_inner", past))
		node.set_meta(&"lod_past_inner", past)
		node.visible = node.visible and past


func _compact() -> void:
	var keep := 0
	for i: int in _nodes.size():
		if not is_instance_valid(_nodes[i]):
			continue
		_nodes[keep] = _nodes[i]
		_centers[keep] = _centers[i]
		_limits[keep] = _limits[i]
		_inner[keep] = _inner[i]
		keep += 1
	_nodes.resize(keep)
	_centers.resize(keep)
	_limits.resize(keep)
	_inner.resize(keep)
