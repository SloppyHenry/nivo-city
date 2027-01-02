class_name DoorClearance
extends RefCounted
## Kept-free zones in front of building entrances and in the driveways of factory gates:
## nothing (trees, bins, benches …) may stand in the doorway. Per entrance a rectangle in xz: door width plus
## [constant SIDE_MARGIN] on each side, from just behind the facade to [constant DEPTH]
## in front of it. Planners ask [method blocks] and move the object along the sidewalk
## ([method shifted]) or drop it.

## Extra width beside the door on each side (m).
const SIDE_MARGIN := 1.0
## Depth of the zone in front of the facade (m); covers the sidewalk.
const DEPTH := 6.0
## Depth behind the facade (canopy columns, steps) (m).
const BACK := 0.5
## Door width if the GLB gives none (m).
const DEFAULT_WIDTH := 1.6
## Vehicle gates: width of the way (m) and how many zones in a row, up to the kerb.
const GATE_WIDTH := 5.0
const GATE_ZONES := 2
## Cell size of the lookup grid (m).
const CELL := 8.0
## Shifts along the sidewalk tried in order (m).
const SHIFTS: Array[float] = [1.5, -1.5, 3.0, -3.0, 4.5, -4.5, 6.0, -6.0]

## Cell -> Array of zones {"c": Vector2, "u": Vector2 (along facade), "v": Vector2 (out), "h": half width}.
var _grid: Dictionary = {}
var _count := 0
## All zones once (for [method sample_points]).
var _zones: Array[Dictionary] = []


## Zones of all entrances of [param buildings] (models without entrance data have none).
static func build(buildings: Array[GlbPlacement]) -> DoorClearance:
	var out := DoorClearance.new()
	var known := {}
	for b: GlbPlacement in buildings:
		var key := b.group + "/" + b.model
		if not known.has(key):
			known[key] = BuildingAssets.exists(key)
		if not known[key]:
			continue
		for e: Dictionary in BuildingAssets.entrances(key):
			out._add(b.transform, e)
		if key == IndustryFence.GATE:
			out._add_lanes(b.transform)
		for r: Dictionary in StationCars.rules(key):
			out._add_gate(b.transform, r)
	GroundOpenings.add_to(out)
	return out


## Number of zones.
func count() -> int:
	return _count


## Adds one zone directly (world xz centre on the facade, outward direction, door width).
func add_zone(center: Vector2, outward: Vector2, width: float) -> void:
	var v := outward.normalized()
	if v.length_squared() < 0.5:
		return
	var zone := {"c": center, "u": Vector2(-v.y, v.x), "v": v, "h": width * 0.5 + SIDE_MARGIN}
	_zones.append(zone)
	var reach := zone["h"] as float + DEPTH
	var lo := Vector2i(floori((center.x - reach) / CELL), floori((center.y - reach) / CELL))
	var hi := Vector2i(floori((center.x + reach) / CELL), floori((center.y + reach) / CELL))
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			var c := Vector2i(x, z)
			if not _grid.has(c):
				_grid[c] = []
			(_grid[c] as Array).append(zone)
	_count += 1


## Does [param p] (world, y ignored) lie in a door zone, with [param radius] for the object's size?
func blocks(p: Vector3, radius: float = 0.0) -> bool:
	if _count == 0:
		return false
	var q := Vector2(p.x, p.z)
	var c := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
	for zone: Dictionary in _grid.get(c, []):
		var d: Vector2 = q - (zone["c"] as Vector2)
		var u := absf(d.dot(zone["u"]))
		var v := d.dot(zone["v"])
		if u < (zone["h"] as float) + radius and v > -BACK - radius and v < DEPTH + radius:
			return true
	return false


## First offset along the sidewalk (from [constant SHIFTS], 0 first) at which [param at]
## (callable s -> Vector3) is free; NAN if none is.
func shifted(at: Callable, radius: float = 0.0) -> float:
	if not blocks(at.call(0.0), radius):
		return 0.0
	for ds: float in SHIFTS:
		if not blocks(at.call(ds), radius):
			return ds
	return NAN


## Every zone as a rectangle (xz).
func outlines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for zone: Dictionary in _zones:
		var c: Vector2 = zone["c"]
		var u := (zone["u"] as Vector2) * (zone["h"] as float)
		var far := c + (zone["v"] as Vector2) * DEPTH
		out.append(PackedVector2Array([c - u, c + u, far + u, far - u]))
	return out


## Points covering every zone about [param step] m apart (xz), for checks done elsewhere.
func sample_points(step: float = 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for zone: Dictionary in _zones:
		var h: float = zone["h"]
		var u: Vector2 = zone["u"]
		var v: Vector2 = zone["v"]
		var a := -h
		while a <= h:
			var d := 0.0
			while d <= DEPTH:
				out.append((zone["c"] as Vector2) + u * a + v * d)
				d += step
			a += step
	return out


## Both driveways of a factory gate: out over the sidewalk and in through the gate.
func _add_lanes(xf: Transform3D) -> void:
	var out3 := xf.basis * Vector3.FORWARD
	for x: float in IndustryFence.LANES:
		for z: float in [IndustryFence.GATE_FRONT, IndustryFence.GATE_FRONT + DEPTH]:
			var pos := xf * Vector3(x, 0.0, z)
			add_zone(Vector2(pos.x, pos.z), Vector2(out3.x, out3.z), IndustryFence.LANE_WIDTH)


## The way out of the gate of bay [param r] stays free up to the street.
func _add_gate(xf: Transform3D, r: Dictionary) -> void:
	var at: Vector2 = r["at"]
	var dir: Vector2 = r["out"]
	var out3 := (xf.basis * Vector3(dir.x, 0.0, dir.y)).normalized()
	var pos := xf * Vector3(at.x, 0.0, at.y)
	for k: int in GATE_ZONES:
		var p := pos + out3 * DEPTH * k
		add_zone(Vector2(p.x, p.z), Vector2(out3.x, out3.z), GATE_WIDTH)


func _add(xf: Transform3D, e: Dictionary) -> void:
	var pos: Vector3 = xf * (e["pos"] as Vector3)
	var dir: Vector2 = e["dir"]
	var out3 := xf.basis * Vector3(dir.x, 0.0, dir.y)
	var width := float(e["width"])
	if width <= 0.0:
		width = DEFAULT_WIDTH
	add_zone(Vector2(pos.x, pos.z), Vector2(out3.x, out3.z), width * xf.basis.get_scale().x)
