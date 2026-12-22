class_name SnowRut
extends RefCounted
## A piece of a rut as plain numbers (xz in m) and its drawing: a strip with a flat bottom and
## soft sides. Pieces that share an end and its side direction join without overlap, so a pass
## counts once everywhere.

## Numbers per piece: from, to, side at from, side at to, half width, strength.
const FLOATS := 10
## Width of the soft side of a rut in m.
const SOFT_M := 0.14


static func make(
	from: Vector2, to: Vector2, side_from: Vector2, side_to: Vector2, half: float, press: float
) -> PackedFloat32Array:
	return PackedFloat32Array(
		[from.x, from.y, to.x, to.y, side_from.x, side_from.y, side_to.x, side_to.y, half, press]
	)


## Middle of the piece at [param i] in [param all].
static func middle(all: PackedFloat32Array, i: int = 0) -> Vector2:
	return Vector2(all[i] + all[i + 2], all[i + 1] + all[i + 3]) * 0.5


## Rough size of the piece at [param i] around its middle (m).
static func radius(all: PackedFloat32Array, i: int = 0) -> float:
	var way := Vector2(all[i + 2] - all[i], all[i + 3] - all[i + 1])
	return way.length() * 0.5 + all[i + 8] + SOFT_M


## Draws all pieces of [param all] on [param item] in map pixels, seen from [param origin] (m).
## The strength goes to the colour channel [param channel] (0 red, 1 green).
static func draw(item: RID, all: PackedFloat32Array, origin: Vector2, channel: int) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var scale := 1.0 / SnowTrails.METERS_PER_PX
	for i: int in range(0, all.size(), FLOATS):
		var press := all[i + 9]
		if press <= 0.0:
			continue
		var full := Color(press, 0.0, 0.0) if channel == 0 else Color(0.0, press, 0.0)
		var base := points.size()
		var outer := all[i + 8] + SOFT_M
		for end: int in 2:
			var at := Vector2(all[i + end * 2], all[i + end * 2 + 1]) - origin
			var side := Vector2(all[i + 4 + end * 2], all[i + 5 + end * 2])
			for w: float in [-outer, -all[i + 8], all[i + 8], outer]:
				points.append((at + side * w) * scale)
				colors.append(Color.BLACK if absf(w) == outer else full)
		for k: int in 3:
			var a := base + k
			indices.append_array([a, a + 1, a + 5, a, a + 5, a + 4])
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(item, indices, points, colors)
