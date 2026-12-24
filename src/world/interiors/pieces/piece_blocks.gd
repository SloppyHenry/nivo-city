class_name PieceBlocks
extends RefCounted
## Furniture one walks into and onto: what blocks is given here by hand as boxes, because one box
## around the whole model would shut people out. All others block as a whole ([HouseFurniture]).

## The low floor of a bowling lane with its run-up is walked on; the machine behind the pins, the
## ball return, the desk and the seats block. The aisle between desk and run-up stays free, also
## across lanes side by side. Boxes: from x, z to x, z, height (m), the pins are at -z.
const LANE: Array[Array] = [
	[-1.0, -20.45, 1.0, -17.9, 3.2],
	[-1.0, -17.9, 1.0, 3.75, 0.15],
	[0.65, 0.5, 1.0, 3.25, 1.1],
	[0.45, 5.0, 1.0, 5.5, 1.2],
	[-1.0, 6.5, 1.0, 7.15, 1.0],
]
const BOXES: Dictionary = {
	"bowlingbahn": LANE + [[-1.0, 5.25, -0.4, 6.5, 1.0], [-0.2, 5.75, 0.35, 6.5, 0.88]],
	"bowlingbahn_vip": LANE + [[-1.0, 5.0, -0.4, 6.5, 1.05], [-0.4, 5.5, 1.0, 6.5, 0.85]],
}


## The boxes of [param part] in its own space, empty if it blocks as a whole.
static func of(part: String) -> Array[AABB]:
	var out: Array[AABB] = []
	for b: Array in BOXES.get(part, []):
		out.append(AABB(Vector3(b[0], 0.0, b[1]), Vector3(b[2] - b[0], b[4], b[3] - b[1])))
	return out
