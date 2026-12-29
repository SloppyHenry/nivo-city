class_name MetroLayout
extends RefCounted
## The subway of a map as the world needs it: stations, shafts and one running timetable per
## line. All numbers come from Rust (`MetroMapNative`); equal maps give equal results on every
## machine, so server and players see the same trains.

## Height of the platform above the rail top and of the street above it (m).
const PLATFORM := 0.95
const STREET := 5.95
## Platform edge beside the axis of the station and distance of the tracks from it (m).
const EDGE := 3.45
const LANE := 2.0
## Opening of a staircase in the pavement (across, along) in m.
const OPENING := Vector2(2.4, 7.5)


## One station: `xf` stands on the rail top, -z points along the axis.
class Hall:
	var id := 0
	var name := ""
	var wall := "fliesen"
	var xf := Transform3D.IDENTITY
	var length := 0.0


## One place for stairs: `xf` stands on the street, one walks in from its -z side.
class Shaft:
	var station := 0
	var place := 0
	var xf := Transform3D.IDENTITY
	var used := false


## One line with its own timetable.
class Line:
	var id := 0
	var name := ""
	var color := Color.WHITE
	## Kind of its trains ([constant MetroStock.KINDS]).
	var kind := MetroStock.KINDS[0]
	var cars := 1
	var stops: Array[int] = []
	var native: RefCounted
	var trains := 0
	## Where its trains leave: station, platform side (1 = +x, -1), last station each.
	var calls := PackedFloat64Array()


var native: RefCounted
var halls: Array[Hall] = []
var shafts: Array[Shaft] = []
var lines: Array[Line] = []

static var _last: MetroLayout = null
static var _last_map: MapData = null


## Layout for [param map]; null without a subway (or without the Rust library).
static func of(map: MapData) -> MetroLayout:
	if map == null or not MapMetro.used(map.metro) or not ClassDB.class_exists(MapMetro.NATIVE):
		return null
	if not is_same(map, _last_map):
		var out := MetroLayout.new()
		_last = out if out._read(map.metro) else null
		_last_map = map
	return _last


## Layout of the map the game runs on.
static func active() -> MetroLayout:
	return of(MapSource.map_for(MapSource.LEGACY_PLAN))


## Drops the remembered layout (the map's subway changed).
static func forget() -> void:
	_last = null
	_last_map = null


func hall(id: int) -> Hall:
	for h: Hall in halls:
		if h.id == id:
			return h
	return null


## Name of the first line that stops at station [param id], "" without one.
func line_at(id: int) -> String:
	for l: Line in lines:
		if id in l.stops:
			return l.name
	return ""


## Station nearest to [param p] (xz); null without stations.
func nearest(p: Vector2) -> Hall:
	var best: Hall = null
	var best_d := INF
	for h: Hall in halls:
		var d := Vector2(h.xf.origin.x, h.xf.origin.z).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = h
	return best


## What leaves from platform [param side] (1 = +x, -1) of station [param id], one text per
## line and direction. A last stop only uses one platform, so the other one says so.
func signs(id: int, side: float) -> PackedStringArray:
	var out := PackedStringArray()
	var others := false
	for l: Line in lines:
		for i: int in range(0, l.calls.size(), 3):
			if int(l.calls[i]) != id:
				continue
			if l.calls[i + 1] == side:
				out.append("%s → %s" % [l.name, hall(int(l.calls[i + 2])).name])
			else:
				others = true
	if out.is_empty():
		out.append("Züge gegenüber" if others else "Kein Zugverkehr")
	return out


func _read(metro: Dictionary) -> bool:
	var json := JSON.stringify(metro, "", true, true)
	native = _parsed(json)
	if native == null:
		return false
	_read_halls(metro)
	var s: PackedFloat64Array = native.call(&"shafts")
	for i: int in range(0, s.size(), 7):
		var shaft := Shaft.new()
		shaft.station = int(s[i])
		shaft.place = int(s[i + 1])
		shaft.xf = Transform3D(Basis(Vector3.UP, s[i + 5]), Vector3(s[i + 2], s[i + 3], s[i + 4]))
		shaft.used = s[i + 6] > 0.5
		shafts.append(shaft)
	for d: Dictionary in metro.get("linien", []):
		_add_line(d, json)
	return true


func _read_halls(metro: Dictionary) -> void:
	var by_id := {}
	for d: Dictionary in metro.get("bahnhoefe", []):
		by_id[int(d["id"])] = d
	var v: PackedFloat64Array = native.call(&"halls")
	for i: int in range(0, v.size(), 6):
		var h := Hall.new()
		h.id = int(v[i])
		h.name = str(by_id[h.id].get("name", ""))
		h.wall = str(by_id[h.id].get("wand", h.wall))
		h.xf = Transform3D(Basis(Vector3.UP, v[i + 4]), Vector3(v[i + 1], v[i + 2], v[i + 3]))
		h.length = v[i + 5]
		halls.append(h)


func _add_line(d: Dictionary, json: String) -> void:
	var line := Line.new()
	line.native = _parsed(json)
	line.id = int(d["id"])
	if line.native == null or not line.native.call(&"start", line.id):
		return
	line.name = str(d.get("name", ""))
	line.color = Color.from_string("#" + str(d.get("farbe", "")), NeonPalette.NEON_CYAN)
	var kind := str(d.get("zug", ""))
	line.kind = kind if kind in MetroStock.KINDS else MetroStock.KINDS[0]
	line.cars = int(d.get("wagen", 1))
	line.stops.assign((d["halte"] as Array).map(func(v: Variant) -> int: return int(v)))
	line.trains = line.native.call(&"train_count")
	line.calls = line.native.call(&"calls", line.id)
	lines.append(line)


static func _parsed(json: String) -> RefCounted:
	var out: RefCounted = ClassDB.instantiate(MapMetro.NATIVE)
	var err: PackedStringArray = out.call(&"read", json)
	return out if err.is_empty() else null
