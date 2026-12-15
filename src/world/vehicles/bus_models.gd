class_name BusModels
extends RefCounted
## Buses from the Blender package `neonpixel-busse` (GLBs in `assets/models/busse/`) in AI
## traffic. [VehicleModels] reads them like cars; this holds what differs: the path, the
## small share in traffic, the parts left out (interior, buttons, displays) and the rear
## section (`hinterwagen`) of the articulated bus, which bends behind the front car.

const PATH := "res://assets/models/busse/%s.glb"
const TYPES: Array[StringName] = [&"stadtbus", &"gelenkbus", &"doppeldecker", &"shuttle"]
## One AI car in this many is a bus.
const EVERY: int = 24
## Name marks of parts that stay out of the AI body.
const SKIP_MARKS: PackedStringArray = [
	"_stopp_", "_tuerknopf_", "_anzeige_halt", "_licht_innen_", "_lenkrad", "_kol_"
]
## Suffix of the articulated rear section.
const REAR := "_hinterwagen"
## Largest bend of the rear section (`knick_max_grad` 42° in the GLB).
const BEND_MAX: float = 0.733
## Body lengths in m (as `laenge_m` in the GLBs), known without loading a model.
const LENGTHS: Dictionary = {
	&"stadtbus": 12.95, &"gelenkbus": 14.9, &"doppeldecker": 13.0, &"shuttle": 4.15
}
## Length of every other AI car in the traffic sim (`CAR_LENGTH` in Rust).
const CAR_LENGTH: float = 4.0


static func is_bus(typ: StringName) -> bool:
	return TYPES.has(typ)


## Body length of [param typ] for gaps in the traffic sim.
static func length_of(typ: StringName) -> float:
	return float(LENGTHS.get(typ, CAR_LENGTH))


## Whether [param mi] or an ancestor up to [param root] is an interior or control part.
static func skipped(mi: Node3D, root: Node) -> bool:
	var node: Node = mi
	while node != null and node != root:
		for mark: String in SKIP_MARKS:
			if node.name.contains(mark):
				return true
		node = node.get_parent()
	return false


## Whether [param mi] belongs to the rear section.
static func on_rear(mi: Node3D, root: Node) -> bool:
	return GlbFlattener._has_suffix(mi, root, REAR)


## The joint of the rear section in the car frame; null without one.
static func rear_node(root: Node3D) -> Node3D:
	for n: Node in root.find_children("*" + REAR, "", true, false):
		return n as Node3D
	return null


## Rear heading after the front moved [param moved] m: the rear section is dragged
## along like a trailer of length [param rear_len] and bends at most [constant BEND_MAX].
static func follow(rear_yaw: float, yaw: float, moved: float, rear_len: float) -> float:
	var k := clampf(absf(moved) / maxf(rear_len, 0.5), 0.0, 1.0)
	var out := rear_yaw + wrapf(yaw - rear_yaw, -PI, PI) * k
	var bend := clampf(wrapf(out - yaw, -PI, PI), -BEND_MAX, BEND_MAX)
	return yaw + bend


## Turns a rear-section transform [param t] by [param bend] around the joint [param joint].
static func bent(t: Transform3D, joint: Vector3, bend: float) -> Transform3D:
	if bend == 0.0:
		return t
	var turn := Transform3D(Basis(Vector3.UP, bend), joint) * Transform3D(Basis.IDENTITY, -joint)
	return turn * t
