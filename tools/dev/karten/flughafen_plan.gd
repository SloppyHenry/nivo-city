extends RefCounted
## Where everything of the airport of Neontal stands. All places are in the airport's own frame:
## u along the runway, v from the runway to the city, turned by [constant TURN] on the map.

const MIDDLE := Vector2(1580, 640)
const TURN := 195.0
const Things := preload("res://tools/dev/karten/flughafen_dinge.gd")
const MOD := AirportModels.MODULE
const JET := "fahrzeuge/air_airliner"
## Key, u, v, turn. The fronts of terminal, tower and cargo hall look to the city, those of hangar
## and fire station to the apron.
const HOUSES := [
	[AirportModels.TERMINAL, 0.0, 67.5, 180.0],
	[AirportModels.CONCOURSE, -41.0, -16.25, 270.0],
	[AirportModels.TOWER, 130.0, 66.75, 180.0],
	[AirportModels.CARGO, 220.0, 75.5, 180.0],
	[AirportModels.HANGAR, -215.0, 12.25, 0.0],
	[AirportModels.FIRE_STATION, -280.0, 9.0, 0.0],
	[AirportModels.CAR_PARK, 60.0, 152.5, 0.0],
	# up from the east, along the front of the terminal, down to the west
	[MOD + "hochstrasse_auffahrt", 32.5, 67.5, 180.0],
	[MOD + "hochstrasse_auffahrt", -32.5, 82.0, 0.0],
	[MOD + "wartedach", -62.0, 100.0, 180.0],
	[MOD + "wartedach", 62.0, 100.0, 180.0],
	[MOD + "wartedach", -33.0, 34.0, 90.0],  # on the way from the bus hall to the pier
	["fahrzeuge/air_cargo_plane", 222.5, 11.9, 0.0],
	["fahrzeuge/air_private_jet", 180.0, -28.0, 315.0],
	["fahrzeuge/air_private_jet", -190.0, -52.0, 200.0],
]
## Paved squares: first middle (u, v), columns, rows.
const PAVED := [
	[-156.0, -76.0, 10, 4],  # around the concourse
	[-132.0, 20.0, 8, 1],
	[-300.0, -76.0, 6, 4],  # hangar and fire station
	[-156.0, 20.0, 1, 1],  # gates of the fence
	[-156.0, 44.0, 3, 1],
	[180.0, 44.0, 1, 1],
	[180.0, -76.0, 4, 5],  # cargo
	[-84.0, 44.0, 8, 3],  # terminal and its drive
	[108.0, 68.0, 3, 2],  # tower
	[180.0, 68.0, 4, 2],  # yard of the cargo hall
	[12.0, 131.7, 5, 2],  # car park
]
const SQUARE := 24.0
const RUNWAY_V := -153.0
const RUNWAY := 48.0
const RUNWAY_COUNT := 13
const TAXI_V := -100.0
const TAXI_COUNT := 25
## Ways from the taxiway to the runway (u).
const LINKS := [-288.0, -96.0, 96.0, 288.0]
## Marked lanes from the taxiway over the apron (u) and their squares.
const LANES := {-216.0: 2, -144.0: 4, 48.0: 4, 216.0: 2}
## Stands at the concourse: which are taken.
const TAKEN := [true, true, false, true, true, true]
const STAND_STEP := 31.0
const STAND_OFF := 31.745
const HALL_HALF := 6.75
const MASTS := [[-168.0, -20.0], [-150.0, 24.0], [72.0, -66.0], [46.0, 24.0], [168.0, -84.0]]
## Fence between the airfield and everything else, open at two gates.
const FENCES := [
	[[-318, 54], [-318, -176], [318, -176], [318, 36], [254, 36]],
	[[190, 36], [180, 36]],
	[[168, 36], [159, 36]],
	[[106, 36], [27, 36]],
	[[-54, 36], [-150, 36]],  # passengers walk from the bus hall below the pier to its stairs
	[[-162, 36], [-172, 36], [-172, 54], [-318, 54]],
]
const FENCE := 12.0
## Level ground: outline (u, v), one part for the airfield, one for the side of the city.
const LEVEL := [
	[[-322, -182], [322, -182], [322, 58], [304, 128], [-20, 124], [-100, 96], [-322, 60]],
	[[-20, 110], [140, 110], [140, 184], [-20, 184]],
]
## Districts: the airport in its own frame, the open country beside its street on the map.
const AIRPORT := [
	[-322, -182], [322, -182], [322, 122], [150, 190], [-110, 190], [-160, 112], [-322, 62]
]
const OPEN_COUNTRY := [[760, 200], [1250, 135], [1540, 145], [1590, 290], [1300, 245], [780, 390]]
## The street from the Schrotthof: points on the map, then in the airport's frame.
const STREET_MAP := [
	[1640, 210], [1641, 250], [1634, 290], [1619, 320], [1604, 350], [1600, 390], [1608, 436]
]
const STREET_OWN := [[-80, 150], [-73, 130], [-58, 117], [-35, 112], [100, 112], [280, 112]]


## Entries for the buildings of the map.
static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h: Array in HOUSES:
		out.append(_entry(h[0], h[1], h[2], h[3]))
	for p: Array in PAVED:
		for i: int in int(p[2]) * int(p[3]):
			var u: float = p[0] + SQUARE * (i % int(p[2]))
			out.append(_entry(MOD + "vorfeld_24m", u, p[1] + SQUARE * (i / int(p[2])), 0.0))
	for i: int in RUNWAY_COUNT:
		var key := MOD + "landebahn_48m"
		if i == 0:  # the eastern end is approached to the west
			key = MOD + "landebahn_schwelle_27"
		elif i == RUNWAY_COUNT - 1:
			key = MOD + "landebahn_schwelle"
		var u := RUNWAY * (i - (RUNWAY_COUNT - 1) * 0.5)
		out.append(_entry(key, u, RUNWAY_V, 90.0 if i > 0 else 270.0))
	for i: int in TAXI_COUNT:
		var u := SQUARE * (i - (TAXI_COUNT - 1) * 0.5)
		var key := MOD + ("rollweg_kreuzung" if LINKS.has(u) or LANES.has(u) else "rollweg_24m")
		out.append(_entry(key, u, TAXI_V, 90.0))
	for u: float in LINKS:
		out.append(_entry(MOD + "rollweg_24m", u, TAXI_V - SQUARE, 0.0))
	for u: float in LANES:
		for i: int in int(LANES[u]):
			out.append(_entry(MOD + "rollweg_24m", u, TAXI_V + SQUARE * (i + 1), 0.0))
	for m: Array in MASTS:
		out.append(_entry(MOD + "vorfeldmast", m[0], m[1], 0.0))
	for t: Array in Things.all(HOUSES[1], TAKEN, STAND_STEP):
		out.append(_entry(t[0], t[1], t[2], t[3]))
	return out + _stands() + _fences()


## The six stands beside the concourse with their aircraft, nose to the building.
static func _stands() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hall: Array = HOUSES[1]
	for i: int in TAKEN.size():
		var side := -1.0 if i < 3 else 1.0
		var v: float = hall[2] + STAND_STEP * (1 - i % 3)
		var turn := 90.0 if side < 0.0 else 270.0
		out.append(_entry(AirportModels.STAND, hall[1] + side * HALL_HALF, v, turn))
		if TAKEN[i]:
			out.append(_entry(JET, hall[1] + side * STAND_OFF, v, turn + 180.0))
	return out


static func _fences() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line: Array in FENCES:
		for i: int in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var count := maxi(roundi(a.distance_to(b) / FENCE), 1)
			var turn := 0.0 if is_equal_approx(a.y, b.y) else 90.0
			for k: int in count:
				var at := a.lerp(b, (k + 0.5) / count)
				out.append(_entry(MOD + "zaun_12m", at.x, at.y, turn))
	return out


static func _entry(key: String, u: float, v: float, turn: float) -> Dictionary:
	var at := world(Vector2(u, v))
	var rot := fposmod(TURN + turn, 360.0)
	return {"key": key, "x": snappedf(at.x, 0.01), "z": snappedf(at.y, 0.01), "rot": rot}


static func world(p: Vector2) -> Vector2:
	return MIDDLE + p.rotated(-deg_to_rad(TURN))


static func areas() -> Array[Dictionary]:
	var airport := PackedVector2Array()
	for p: Array in AIRPORT:
		airport.append(world(Vector2(p[0], p[1])).snappedf(0.1))
	var open := PackedVector2Array()
	for p: Array in OPEN_COUNTRY:
		open.append(Vector2(p[0], p[1]))
	return [_area("FLUGHAFEN", airport), _area("INDUSTRIEBRACHE", open)]


static func _area(name: String, line: PackedVector2Array) -> Dictionary:
	var box := GlbPlacement.bounds(line)
	var rect := [box.position.x, box.position.y, box.end.x, box.end.y]
	var points := []
	for p: Vector2 in line:
		points.append([p.x, p.y])
	return {"name": name, "rect": rect, "polygon": points}


static func street() -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in STREET_MAP:
		out.append(Vector2(p[0], p[1]))
	for p: Array in STREET_OWN:
		out.append(world(Vector2(p[0], p[1])).snappedf(0.01))
	return out


## Distance of [param at] on the map to the level ground (m).
static func distance(at: Vector2) -> float:
	var p := (at - MIDDLE).rotated(deg_to_rad(TURN))
	var best := INF
	for part: Array in LEVEL:
		var poly := PackedVector2Array()
		for q: Array in part:
			poly.append(Vector2(q[0], q[1]))
		if Geometry2D.is_point_in_polygon(p, poly):
			return 0.0
		for i: int in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best
