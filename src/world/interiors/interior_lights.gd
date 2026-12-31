class_name InteriorLights
extends RefCounted
## Light list of an interior floor: {pos, farbe, energie, weite} per light, with `raum` (box of
## the room it lights) for those of which only the nearest are lit ([InteriorLightPicker]).
## Thread-safe, pure data; [InteriorRoom] makes the lights.

## At most this many lights of the model and fill lights are lit at once ([method most]).
const MAX_LIGHTS := 8
const MAX_FILL := 20
const ROOM := "raum"
const FILL := "fuell"
## The second fill light of a room.
const MORE := "zweites"
const STAIRS := "treppenhaus"
## Lights whose strength follows their room; `licht` of a room (share) dims it, as in a control room.
const FITTED := "passend"
const HOME := "wohnlich"
const FRONT: Array[String] = ["_licht_neon", "_licht_blau"]
## GLB lights carry Blender watts (energy ~3000, range 4096 m): color stays, strength is
## normalized. These hold where the size of the room is unknown or [VenueLights] do the work.
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 6.0
const FILL_ENERGY := 0.4
const FILL_RANGE := 7.0
## A light reaches the corners of its share of the room: half the diagonal of that part of the
## floor plus this share of the height. At least and at most (m).
const HEIGHT_SHARE := 0.8
const REACH_MIN := 4.0
const REACH_MAX := 20.0
## Energy per meter of reach: a light that has to reach further is stronger, so small and large
## rooms are equally bright. Where the lights of a room overlap, each gives less.
const ENERGY_PER_M := 0.23
const OVERLAP := 0.6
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
## Share of warm light in the color of a lamp, so cool ones do not make a room cold.
const WARM := 0.4
## Houses with a furniture list have light walls and lamps of their own: less from the ceiling.
## The others stand in dark colors and have nothing but these.
const FURNISHED := 0.62
const EMPTY := 1.8
## Rooms of a home and shops have the lightest walls and floors: softer still.
const HOMELY := 0.37
const HOME_KINDS: Array[String] = ["laden", "wohnen", "schlafen", "bad", "kueche", "ankleide"]
## Height of a fill light: this share of the room, but at least so far above the floor (m).
const FILL_SHARE := 0.7
const FILL_HEIGHT := 2.0
## Lamps in a wall or just above the ceiling still belong to the room (m).
const EDGE := 0.3
const CEILING := 0.25
## Every room of a model has it; the one room that stands for a whole apartment does not.
const KIND := "typ"
## One meter up or down counts like so many meters to the side: the own storey comes first.
const STOREY := 100.0
## Middle of the figure above its feet, and the lead of a light that is lit already (m).
const FIGURE := 1.0
const STAY := 1.0


## All lights of the floor: the model's own [param lights], and a fill light in every room of
## [param rooms] that has none. [param level] -1 = rooms of all levels, [param high] = storey
## height. With [param venue] the lights of the largest room at street level are only a base.
static func plan(
	lights: Array[Dictionary], rooms: Array, level: int, high: float, venue := false
) -> Array[Dictionary]:
	var here := rooms.filter(_is_on.bind(level))
	var boxes: Array[AABB] = []
	for r: Dictionary in here:
		boxes.append(room_box(r, high - CEILING))
	var hall := _hall(here, boxes) if venue else -1
	var at := lights.map(
		func(l: Dictionary) -> int: return room_at(boxes, l["pos"] as Vector3, EDGE)
	)
	var out: Array[Dictionary] = []
	for i: int in lights.size():
		var l := lights[i]
		var room: int = at[i]
		if room < 0 and _is_outside(l):
			continue
		var plain: bool = room < 0 or room == hall or not here[room].has(KIND)
		var one := one(l["pos"], l["farbe"], LIGHT_ENERGY, LIGHT_RANGE)
		if l.has("energie"):
			one["energie"] = float(l["energie"])
			one["weite"] = float(l["weite"])
		elif not plain:
			_fit(one, boxes[room], at.count(room))
		one[ROOM] = AABB(l["pos"], Vector3.ZERO) if room < 0 else boxes[room]
		out.append(one)
	for i: int in here.size():
		var plain: bool = i == hall or not here[i].has(KIND)
		if at.has(i) and not plain:
			continue
		var up := FILL_HEIGHT if plain else maxf(boxes[i].size.y * FILL_SHARE, FILL_HEIGHT)
		var pos := boxes[i].get_center()
		pos.y = boxes[i].position.y + up
		var sides := sides_of(here[i], boxes[i])
		for side: float in sides:
			var at_side := pos + Vector3(side, 0.0, 0.0)
			var fill := one(at_side, NeonPalette.LAMP_WARM, FILL_ENERGY, FILL_RANGE)
			if not plain:
				_fit(fill, boxes[i], sides.size())
			fill[ROOM] = boxes[i]
			fill[FILL] = true
			fill[MORE] = side > 0.0
			out.append(fill)
	for l: Dictionary in out:
		var room := boxes.find(l[ROOM])
		l[HOME] = room >= 0 and HOME_KINDS.has(str(here[room].get(KIND, "")))
		l["licht"] = float(here[room].get("licht", 1.0)) if room >= 0 else 1.0
	_even_out(out)
	return out


## Where the fill lights of [param room] hang, from its middle to the side (m): the middle of a
## stairwell is the wall between its flights, so both sides get one.
static func sides_of(room: Dictionary, box: AABB) -> Array[float]:
	if str(room.get(KIND, "")) != STAIRS:
		return [0.0]
	return [-box.size.x / 4.0, box.size.x / 4.0]


## Share of its strength that [param light] gets in a house with or without furniture.
static func share(light: Dictionary, furnished: bool) -> float:
	if not light.has(FITTED):
		return 1.0
	if not furnished:
		return EMPTY
	return (HOMELY if light.get(HOME, false) else FURNISHED) * float(light.get("licht", 1.0))


## How many of the [param lights] of a [method plan] are lit at once.
static func most(lights: Array) -> int:
	var own := 0
	var more := 0
	var rooms := {}
	for l: Dictionary in lights:
		if not l.has(ROOM):
			continue
		own += 0 if l.has(FILL) else 1
		more += int(l.get(MORE, false))
		if (l[ROOM] as AABB).has_volume():
			rooms[l[ROOM]] = true
	return mini(own, MAX_LIGHTS) + mini(rooms.size() + more, MAX_FILL)


## Those of [param lights] between the heights [param y0] and [param y1].
static func between(lights: Array[Dictionary], y0: float, y1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l: Dictionary in lights:
		var y := (l["pos"] as Vector3).y
		if y >= y0 and y <= y1:
			out.append(l)
	return out


static func one(pos: Vector3, color: Color, energy: float, reach: float) -> Dictionary:
	return {"pos": pos, "farbe": color, "energie": energy, "weite": reach}


## Reach of one of [param count] lights that share the room [param size] (m).
static func reach(size: Vector3, count: int) -> float:
	var part := size.x * size.z / maxi(count, 1)
	var wide := maxf(minf(size.x, size.z), 0.1)
	var long := maxf(sqrt(part), part / wide)
	var corner := Vector2(long, part / maxf(long, 0.1)).length() * 0.5
	return clampf(corner + size.y * HEIGHT_SHARE, REACH_MIN, REACH_MAX)


## Energy of one of [param count] lights with [param far] m of reach in the room [param size].
static func energy(size: Vector3, count: int, far: float) -> float:
	var overlap := minf(PI * far * far * count / maxf(size.x * size.z, 0.1), count)
	return ENERGY_PER_M * far / maxf(1.0, overlap * OVERLAP)


## Indices of the [param count] lights to be lit for a figure with its feet at [param feet],
## nearest first, measured to the [param boxes] of their rooms. Those in [param lit] stay
## until another one is clearly nearer.
static func nearest(
	boxes: Array[AABB], feet: Vector3, count: int, lit: PackedInt32Array = []
) -> PackedInt32Array:
	var order: Array[Vector2] = []
	for i: int in boxes.size():
		var way := _way_to(boxes[i], feet + Vector3.UP * FIGURE)
		var cost := Vector2(way.x, way.z).length() + way.y * STOREY
		order.append(Vector2(cost - (STAY if lit.has(i) else 0.0), i))
	order.sort()
	var out := PackedInt32Array()
	for k: int in mini(count, order.size()):
		out.append(int(order[k].y))
	return out


## Middle of a room of the model data (Blender x/y) in Godot, at height 0.
static func room_center(room: Dictionary) -> Vector3:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	return Vector3((float(xs[0]) + float(xs[1])) * 0.5, 0.0, -(float(ys[0]) + float(ys[1])) * 0.5)


## Box of a room of the model data in Godot; [param high] if it does not say its height.
static func room_box(room: Dictionary, high: float) -> AABB:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	var up := float(room.get("hoehe_m", high))
	var size := Vector3(float(xs[1]) - float(xs[0]), up, float(ys[1]) - float(ys[0])).abs()
	var floor_y := float(room.get("boden_z", CEILING))
	return AABB(room_center(room) + Vector3(-size.x * 0.5, floor_y, -size.z * 0.5), size)


## Signs and warning lights at the front of a house do not shine through its walls.
static func _is_outside(light: Dictionary) -> bool:
	var name := str(light.get("name", ""))
	return FRONT.any(func(part: String) -> bool: return name.contains(part))


## Smallest of [param boxes] around [param pos], as the box of a hall also holds the rooms below
## its rows; -1 = none.
static func room_at(boxes: Array[AABB], pos: Vector3, edge := 0.0) -> int:
	var best := -1
	for i: int in boxes.size():
		if not boxes[i].grow(edge).has_point(pos):
			continue
		if best < 0 or boxes[i].get_volume() < boxes[best].get_volume():
			best = i
	return best


static func _fit(light: Dictionary, room: AABB, count: int) -> void:
	light["farbe"] = (light["farbe"] as Color).lerp(NeonPalette.LAMP_WARM, WARM)
	light["weite"] = reach(room.size, count)
	light["energie"] = energy(room.size, count, light["weite"])
	light[FITTED] = true


## Turns the fitted [param lights] up or down until all rooms of a storey are equally bright.
static func _even_out(lights: Array[Dictionary]) -> void:
	var rooms := {}
	for i: int in lights.size():
		if lights[i].has(FITTED):
			(rooms.get_or_add(lights[i][ROOM], []) as Array).append(i)
	var shares := {}
	var gets := {}
	for box: AABB in rooms:
		shares[box] = 1.0
		gets[box] = _shining_in(lights, box)
	for round: int in ROUNDS:
		var next := {}
		for box: AABB in rooms:
			var own := 0.0
			var other := 0.0
			for i: int in gets[box]:
				if lights[i][ROOM] == box:
					own += gets[box][i]
				else:
					other += gets[box][i] * float(shares.get(lights[i][ROOM], 1.0))
			next[box] = clampf((EVEN - other) / maxf(own, 0.01), DOWN, UP)
		shares = next
	for box: AABB in rooms:
		for i: int in rooms[box]:
			lights[i]["energie"] *= shares[box]


## What each of [param lights] on the storey of [param box] gives there on average: {index: sum}.
static func _shining_in(lights: Array[Dictionary], box: AABB) -> Dictionary:
	var out := {}
	for i: int in lights.size():
		var room: AABB = lights[i][ROOM]
		var far: float = lights[i]["weite"]
		if absf(room.position.y - box.position.y) > FIGURE or not box.grow(far).intersects(room):
			continue
		var sum := 0.0
		for spot: Vector2 in SPOTS:
			var at := box.position + box.size * Vector3(spot.x, 0.0, spot.y) + Vector3.UP * FIGURE
			var way := maxf(at.distance_to(lights[i]["pos"]), LEAST_WAY)
			if way < far:
				sum += pow(1.0 - pow(way / far, 4.0), 2.0) / way
		if sum > 0.0:
			out[i] = sum / SPOTS.size() * float(lights[i]["energie"])
	return out


static func _is_on(room: Variant, level: int) -> bool:
	return room is Dictionary and (level < 0 or int(room.get("etage", 0)) == level)


## The largest room at street level, as in [method VenueLights.hall_box].
static func _hall(rooms: Array, boxes: Array[AABB]) -> int:
	var best := -1
	for i: int in boxes.size():
		if int(rooms[i].get("etage", 0)) != 0:
			continue
		if best < 0 or _area(boxes[i]) > _area(boxes[best]):
			best = i
	return best


static func _area(box: AABB) -> float:
	return box.size.x * box.size.z


## How far [param p] is outside of [param box] on each axis.
static func _way_to(box: AABB, p: Vector3) -> Vector3:
	return (box.position - p).max(p - box.end).max(Vector3.ZERO)
