class_name NearDetail
extends RefCounted
## How long a building keeps its full model. The mid stages have a tenth of the triangles or less,
## and many models ask for theirs at 35 m, where one still sees every window sill. Here is the
## least distance for all of them. It follows the size of the model and the height of the picture,
## so no model has to be exported again.
##
## A stack of houses switches as a whole. The distance counts from its closest house, so a stack
## whose houses are all further away costs nothing more.

## Least distance (m) for a house in a picture of [constant LINES] lines. Measured on the Mac: up to
## 50 m ([constant MARGIN] included) 0.4 ms at most in the old town, up to 60 m 0.8 ms.
const HOUSE := 45.0
const LINES := 720.0
## Small things (building site, front yard) have small details: this many times their longest edge,
## but at least [constant SMALL] m.
const PER_SIZE := 9.0
const SMALL := 35.0
## A close house switches within this many m of its distance, not within the wide
## [constant LodSwitch.HYSTERESIS] of whole stacks: each full model more has to be worth it.
const MARGIN := 5.0
## Factor at the coarsest and the finest picture.
const FACTOR := Vector2(0.6, 1.3)
## On both halves of a stack: where its houses stand and up to where they stay detailed.
const META_AT := &"detail_at"
const META_UNTIL := &"detail_until"

## Comparisons: 0 takes the distances of the models as they are.
static var share := 1.0


## Marks the full model and the mid stage [param halves] of the houses [param xfs] and returns them.
static func kept(halves: Array[Node3D], key: String, xfs: Array[Transform3D]) -> Array[Node3D]:
	var until := least(BuildingAssets.aabb(key).size, Settings.data.graphics.render_height) * share
	if until <= BuildingAssets.mitte_ab(key):
		return halves
	var at := PackedVector3Array()
	for x: Transform3D in xfs:
		at.append(x.origin)
	for half: Node3D in halves:
		half.set_meta(META_AT, at)
		half.set_meta(META_UNTIL, until)
	return halves


## How far (m) [param eye] is beyond the end of the full model of [param node]: [param usual] by the
## limit of the stack, less while one of its houses is close.
static func beyond(node: Node3D, eye: Vector3, usual: float) -> float:
	if usual <= -LodSwitch.HYSTERESIS or not node.has_meta(META_AT):
		return usual
	var until: float = node.get_meta(META_UNTIL)
	if usual > until + MARGIN:  # then no house can be close
		return usual
	var closest := INF
	for at: Vector3 in node.get_meta(META_AT) as PackedVector3Array:
		closest = minf(closest, eye.distance_to(at))
	return minf(usual, (closest - until) * LodSwitch.HYSTERESIS / MARGIN)


## Least distance (m) for a model of [param size] m in a picture of [param lines] lines.
static func least(size: Vector3, lines: float) -> float:
	var long := maxf(size.y, maxf(size.x, size.z))
	return clampf(long * PER_SIZE, SMALL, HOUSE) * clampf(lines / LINES, FACTOR.x, FACTOR.y)
