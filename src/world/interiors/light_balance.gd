class_name LightBalance
extends RefCounted
## Makes the rooms of a storey equally bright: turns the lights of [InteriorLights] down or up,
## counting in what shines over from next door. Thread-safe, pure data.

## Brightness every room comes to, together with what shines in from next door: the lights cast
## no shadows. By at most these factors the lights of a room are turned down or up for it.
const EVEN := 0.95
const DOWN := 0.35
const UP := 1.4
const ROUNDS := 3
## Points of a room where that is measured (share of its floor), at the middle of a figure.
const SPOTS: Array[Vector2] = [
	Vector2(0.5, 0.5),
	Vector2(0.25, 0.25),
	Vector2(0.75, 0.25),
	Vector2(0.25, 0.75),
	Vector2(0.75, 0.75)
]
const LEAST_WAY := 0.8


## Turns the fitted [param lights] up or down until all rooms of a storey are equally bright.
static func even_out(lights: Array[Dictionary]) -> void:
	var rooms := {}
	for i: int in lights.size():
		if lights[i].has(InteriorLights.FITTED):
			(rooms.get_or_add(lights[i][InteriorLights.ROOM], []) as Array).append(i)
	var shares := {}
	var gets := {}
	for box: AABB in rooms:
		shares[box] = 1.0
		gets[box] = shining_in(lights, box)
	for round: int in ROUNDS:
		var next := {}
		for box: AABB in rooms:
			var own := 0.0
			var other := 0.0
			for i: int in gets[box]:
				if lights[i][InteriorLights.ROOM] == box:
					own += gets[box][i]
				else:
					other += gets[box][i] * float(shares.get(lights[i][InteriorLights.ROOM], 1.0))
			next[box] = clampf((EVEN - other) / maxf(own, 0.01), DOWN, UP)
		shares = next
	for box: AABB in rooms:
		for i: int in rooms[box]:
			lights[i]["energie"] *= shares[box]


## What each of [param lights] on the storey of [param box] gives there on average: {index: sum}.
static func shining_in(lights: Array[Dictionary], box: AABB) -> Dictionary:
	var out := {}
	for i: int in lights.size():
		var room: AABB = lights[i][InteriorLights.ROOM]
		var far: float = lights[i]["weite"]
		if (
			absf(room.position.y - box.position.y) > InteriorLights.FIGURE
			or not box.grow(far).intersects(room)
		):
			continue
		var sum := 0.0
		for spot: Vector2 in SPOTS:
			var at := (
				box.position
				+ box.size * Vector3(spot.x, 0.0, spot.y)
				+ Vector3.UP * InteriorLights.FIGURE
			)
			var way := maxf(at.distance_to(lights[i]["pos"]), LEAST_WAY)
			if way < far:
				sum += pow(1.0 - pow(way / far, 4.0), 2.0) / way
		if sum > 0.0:
			out[i] = sum / SPOTS.size() * float(lights[i]["energie"])
	return out
