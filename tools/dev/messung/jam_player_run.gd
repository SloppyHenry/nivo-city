extends RefCounted
## The run of `jam_player.gd`, loaded once the autoloads are there.

const JamTight := preload("res://tools/dev/messung/jam_tight.gd")
const DT := 0.1
## A car standing this long (s) is stuck; longer than any red light.
const JAM := 60.0
## Standing this long (s) at the end, a jam does not come undone any more.
const LASTING := 300.0
## As far (m) as a player makes out single cars.
const SIGHT := 150.0
const EYE := 2.5
const ARENA := Vector3(545.0, 0.0, -190.0)
const CROSSING := Vector3(-132.0, 0.0, 132.0)
const TOUR: Array[Vector3] = [
	ARENA, CROSSING, Vector3(-90, 0, -218), Vector3(174, 0, 130), Vector3(290, 0, 442)
]
const CRUISE := 8.0
## The player overtakes after waiting this long (s) behind a car.
const PATIENCE := 10.0

var _time := [0.0]
var _traffic: VehicleTraffic
var _net: LaneNet
var _planes: Array[Plane] = []
var _eye := Vector3.ZERO
var _look := Vector3.FORWARD
var _stands: Dictionary[Vehicle, float] = {}
## Standing while in sight, without a break.
var _seen: Dictionary[Vehicle, float] = {}
var _last: Dictionary[Vehicle, Vector3] = {}
var _long: Dictionary[Vehicle, bool] = {}
var _places := {}
var _stats := {"seen": 0.0, "long": 0, "told": 0, "jumps": 0, "pops": 0, "near": 0, "way": 0.0}
var _most := 0
var _shown := 0
var _tight := JamTight.new()
## Second player, driving; the first one stands at the junction.
var _guest := Vector3.INF
## Time (µs) the traffic took to compute.
var _cost := 0
# The tour: piece, place on it, the pieces to come and the time behind a car.
var _piece := -1
var _s := 0.0
var _path := PackedInt32Array()
var _stop := 0
var _behind := 0.0


func run(root: Node, args: Dictionary) -> void:
	var dir: String = args["karte"] if args["karte"] != "" else MapSource.NEONTAL_DIR
	var city := TestSimTrace.build_city(root, _time, dir)
	assert(MapSource.last_error.is_empty(), MapSource.last_error)
	var life := city.life
	_traffic = life.vehicles
	_net = life.router.net
	for k: int in int(float(args["start"]) / DT):
		_time[0] = float(_time[0]) + DT
		life.controller.tick(DT)
	_place(args["spieler"])
	var server: bool = args["art"] == "server"
	var steps := int(float(args["minuten"]) * 60 / DT)
	for k: int in steps:
		_time[0] = float(_time[0]) + DT
		life.controller.tick(DT)
		if args["spieler"] == "fahrt":
			_drive()
		elif args["spieler"] == "zwei":
			_drive_guest()
		_aim()
		if server:
			_traffic.extra_origins = [_eye] as Array[Vector3]
		if _guest.is_finite():
			var others: Array[Vector3] = [_guest]
			if server:
				others.append(_eye)
			_traffic.extra_origins = others
		_traffic._apply_activity(Vector3.INF if server else _eye)
		if not server:
			_traffic.sim.call(&"watch", _planes)
		var before := Time.get_ticks_usec()
		_traffic.step(DT)
		_cost += Time.get_ticks_usec() - before
		life.citizens.step(DT)
		_count(k * DT)
		if (k + 1) % 6000 == 0:
			_report((k + 1) * DT)
	_sum_up()
	MapSource.reset()
	city.free()


func _place(player: String) -> void:
	var stands := player in ["kreuzung", "zwei"]
	var at := CROSSING + Vector3(14, 0, 14) if stands else ARENA
	_piece = _nearest(at)
	_s = _net.pieces[_piece].length * 0.5
	if stands:
		_eye = at + Vector3.UP * EYE
		_look = (CROSSING - at).normalized()
	else:
		_from_lane()
	print("SPIELER %s auge=%s blick=%s" % [player, _eye.round(), _look])


func _from_lane() -> void:
	var h := _net.heading_at(_piece, _s)
	_look = Vector3(h.x, 0, h.y)
	_eye = _net.point_at(_piece, _s) - _look * 6.0 + Vector3.UP * EYE


func _nearest(at: Vector3) -> int:
	var best := -1
	var least := INF
	for i: int in _net.lane_indices():
		var p := _net.point_at(i, _net.pieces[i].length * 0.5)
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d < least:
			least = d
			best = i
	return best


## The camera of the game with its options, from the eye along the look.
func _aim() -> void:
	var g := Settings.data.graphics
	var lens := Projection.create_perspective(
		float(g.fov), 16.0 / 9.0, 0.1, ViewRanges.camera_far(g.view_distance)
	)
	var pose := Transform3D(Basis.looking_at(_look), _eye)
	_planes.clear()
	for side: int in 6:
		_planes.append(pose * lens.get_projection_plane(side))


func _in_view(p: Vector3) -> bool:
	return _planes.all(func(k: Plane) -> bool: return not k.is_point_over(p))


func _drive() -> void:
	var here := _net.point_at(_piece, _s)
	var h := _net.heading_at(_piece, _s)
	var blocked := false
	for v: Vehicle in _traffic.vehicles:
		var to := Vector2(v.position.x - here.x, v.position.z - here.z)
		var ahead := to.dot(h)
		if ahead > 1.0 and ahead < 7.5 and absf(to.cross(h)) < 1.6:
			blocked = true
			break
	_behind = _behind + DT if blocked else 0.0
	if not blocked or _behind > PATIENCE:
		_s += CRUISE * DT
	while _s >= _net.pieces[_piece].length:
		_s -= _net.pieces[_piece].length
		if _path.is_empty():
			_stop = (_stop + 1) % TOUR.size()
			_path = _way(_piece, _nearest(TOUR[_stop]))
		if _path.is_empty():
			_piece = _nearest(TOUR[_stop])
			_s = 0.0
			break
		_piece = _path[0]
		_path.remove_at(0)
	_from_lane()
	_traffic.extra_obstacles = [Vector2(here.x, here.z)] as Array[Vector2]


func _drive_guest() -> void:
	var first := [_eye, _look]
	_drive()
	_guest = _eye
	_eye = first[0]
	_look = first[1]


## Beside the second player, whose camera nobody knows.
func _by_guest(p: Vector3) -> bool:
	return _guest.is_finite() and p.distance_to(_guest) < 60.0


## Fewest pieces from [param from] to [param to], without the first.
func _way(from: int, to: int) -> PackedInt32Array:
	var came := {from: -1}
	var open := [from]
	while not open.is_empty() and not came.has(to):
		var next := []
		for i: int in open:
			for o: int in _net.pieces[i].next:
				if not came.has(o):
					came[o] = i
					next.append(o)
		open = next
	var out := PackedInt32Array()
	var at := to if came.has(to) else from
	while at != from:
		out.insert(0, at)
		at = came[at]
	return out


func _count(t: float) -> void:
	_tight.look(_traffic.vehicles, t)
	var all: PackedFloat64Array = _traffic.sim.call(&"lane_state")
	for i: int in _traffic.vehicles.size():
		var v := _traffic.vehicles[i]
		if StationCars.is_bay_car(v):
			continue
		var p := v.position
		var near := Vector2(p.x - _eye.x, p.z - _eye.z).length()
		var sight := (near < SIGHT and _in_view(p + Vector3.UP)) or _by_guest(p)
		var before: Vector3 = _last.get(v, p)
		_last[v] = p
		if before.distance_to(p) > 25.0:
			_jump(before, p, sight)
		var speed: float = all[i * 3 + 2]
		_stats["way"] += speed * DT
		var stood: float = _stands.get(v, 0.0)
		_stands[v] = stood + DT if speed < 0.05 else 0.0
		if stood <= JAM and _stands[v] > JAM:
			_stats["told"] += 1
			var spot := (p / 40.0).round() * 40.0
			_places[spot] = int(_places.get(spot, 0)) + 1
		var seen: float = _seen.get(v, 0.0) + DT if speed < 0.05 and sight else 0.0
		_seen[v] = seen
		_stats["seen"] = maxf(_stats["seen"], seen)
		if seen > 120.0 and not _long.get(v, false):
			_stats["long"] += 1
			if int(_stats["long"]) <= 12:
				print("VORAUGEN t=%.0f %s ort=%s abstand=%.0f" % [t, v.typ, p.round(), near])
		_long[v] = seen > 120.0
		if seen > JAM and seen <= JAM + DT and near < 60.0 and _shown < 4:
			_shown += 1
			_around(v, all, t)


## Who stands around [param car]: place, piece of lane (L = path through a junction), speed, how
## long, and how far from the player.
func _around(car: Vehicle, all: PackedFloat64Array, t: float) -> void:
	print("UMGEBUNG t=%.0f %s" % [t, car.position.round()])
	for i: int in _traffic.vehicles.size():
		var v := _traffic.vehicles[i]
		if v.position.distance_to(car.position) > 40.0:
			continue
		var piece := int(all[i * 3])
		var p := _net.pieces[piece]
		var text := "   %s ort=%s stück=%d%s s=%.1f/%.1f v=%.1f steht=%.0f auge=%.0f"
		var kind := "" if p.src < 0 else "L"
		var at := v.position.round()
		var far := v.position.distance_to(_eye)
		var way := [all[i * 3 + 1], p.length, all[i * 3 + 2]]
		var stood: float = _stands.get(v, 0.0)
		print(text % ([v.typ, at, piece, kind] + way + [stood, far]))


## Cars that turn up elsewhere: in all, out of or into the picture, and right beside the player.
func _jump(from: Vector3, to: Vector3, sight: bool) -> void:
	_stats["jumps"] += 1
	var was := from.distance_to(_eye) < SIGHT and _in_view(from + Vector3.UP)
	_stats["pops"] += int(was or sight or _by_guest(from))
	_stats["near"] += int(minf(from.distance_to(_eye), to.distance_to(_eye)) < 60.0)


func _report(t: float) -> void:
	var stuck := 0
	var close := 0
	for v: Vehicle in _stands:
		if _stands[v] > JAM:
			stuck += 1
			close += int(v.position.distance_to(_eye) < SIGHT and _in_view(v.position + Vector3.UP))
	_most = maxi(_most, close)
	var mean: float = _stats["way"] / (t * maxi(1, _stands.size()))
	var text := "SPIELERLAUF t=%.0f autos=%d fest=%d in_sicht=%d tempo=%.2f ms=%.3f"
	print(text % [t, _stands.size(), stuck, close, mean, _cost * DT / 1000.0 / t])


func _sum_up() -> void:
	print(
		"SPIELERLAUF längster vor Augen %.0f s, über 120 s: %d" % [_stats["seen"], _stats["long"]]
	)
	var text := "SPIELERLAUF Sprünge %d, im Bild %d, unter 60 m %d, je über 60 s fest %d"
	print(text % [_stats["jumps"], _stats["pops"], _stats["near"], _stats["told"]])
	print("SPIELERLAUF ineinander %s" % _tight)
	var lasting := _stands.keys().filter(func(v: Vehicle) -> bool: return _stands[v] > LASTING)
	print("SPIELERLAUF am Ende über %.0f s fest: %d" % [LASTING, lasting.size()])
	if _traffic.sim.has_method(&"ways_out"):
		print("SPIELERLAUF Notausgang %d" % _traffic.sim.call(&"ways_out"))
	var spots := _places.keys()
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return _places[a] > _places[b])
	for spot: Vector3 in spots.slice(0, 4):
		print("SPIELERLAUF Ort %s: %d" % [spot, _places[spot]])
