class_name PetLeash
extends Node3D
## Leash of a player's pet from `leine.glb`: the grip in the hand and twelve rope links that
## sag between hand and collar and lie on the ground when the pet is close.

const MODEL := "res://assets/models/waren/leine.glb"
const LINKS := 12
## Length of one rope link (m); a longer way stretches the links.
const LINK := 0.125
## Where the rope leaves the grip.
const ROPE_START := Vector3(0.0, 0.013, -0.075)
const GROUND_CLEAR := 0.02
const SHORT := 0.001

var _grip: Node3D
var _links: Array[Node3D] = []


func _init() -> void:
	name = "Leine"
	top_level = true
	var model := NearModel.spawn(MODEL)
	if model == null:
		return
	for i: int in range(LINKS, 0, -1):  # the last link first: each hangs on the one before
		_links.push_front(_take(model, "leine_seil_%d" % i))
	for part: String in ["leine_rolle", "leine_halsband"]:
		var node := model.find_child(part, true, false)
		if node != null:
			node.free()
	_grip = _take(model, "leine")
	model.free()


## Spans the leash from [param hand] to the collar at [param to] above ground [param floor_y].
func span(hand: Vector3, to: Vector3, floor_y: float) -> void:
	if _grip == null or _links.has(null):
		return
	var ahead := Vector3(to.x - hand.x, 0.0, to.z - hand.z)
	_grip.transform = Transform3D(_facing(ahead), hand)
	var start := _grip.transform * ROPE_START
	var way := start.distance_to(to)
	# A parabola as long as the rope: length = way + 8 sag² / (3 way).
	var sag := sqrt(maxf(0.0, 0.375 * way * (LINKS * LINK - way)))
	var from := start
	for i: int in LINKS:
		var t := float(i + 1) / LINKS
		var next := start.lerp(to, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		next.y = maxf(next.y, floor_y + GROUND_CLEAR)
		var step := next - from
		var stretch := Vector3(1.0, 1.0, maxf(step.length(), SHORT) / LINK)
		_links[i].transform = Transform3D(_facing(step).scaled_local(stretch), from)
		from = next


## Basis whose -z points along [param way].
static func _facing(way: Vector3) -> Basis:
	if way.length() < SHORT:
		return Basis.IDENTITY
	var dir := way.normalized()
	return Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)


## Moves node [param part] of [param model] over to this leash.
func _take(model: Node3D, part: String) -> Node3D:
	var node := model.find_child(part, true, false) as Node3D
	if node != null:
		node.owner = null
		node.get_parent().remove_child(node)
		add_child(node)
	return node
