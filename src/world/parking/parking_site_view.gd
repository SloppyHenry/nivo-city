class_name ParkingSiteView
extends Node3D
## One car park on the map as seen from nearby: rooms below and inside, furniture list, lights,
## moving barriers, lane signals and the number of free bays. Loads in the background when the
## camera comes close ([method look_from]) and goes again when it leaves. The shell itself is a
## building like all others; the rules are on the server ([ParkingDesk]).

signal built

const SHOW_M := 150.0
const DROP_M := 200.0
const PIECES_M := 150.0
const ROOM_M := 90.0
const LIGHT_M := 38.0
const PROPS := "props/"
const SIGNAL_FREE := "spursignal_frei"
const SIGNAL_SHUT := "spursignal_gesperrt"
## A barrier of the list belongs to the lane whose middle is this close (m).
const LANE_M := 6.0
const ROOMS: Array[String] = ["_innen", "_aufzug"]
const LIGHT := "_licht_"
## Booms that are parts of the model itself.
const OWN_BOOM := "_schranke_"
const MACHINE := "props/parkscheinautomat"

## Name of the site ([ParkingSites]) and its model.
var site := ""
var key := ""
## Middles of its barriers in world space, in the order of the state.
var gates: Array[Vector3] = []
## Where its ticket machines stand (world).
var machines: Array[Vector3] = []
var free := -1
var up: Array = []
var booms: Array[ParkingBoom] = []
var boards: Array[ParkingBoard] = []
var furniture: HouseFurniture = null
var _content: Node3D = null
var _loading: Array[String] = []
var _half := 0.0
var _signals: Array[Node3D] = []


static func create(p: GlbPlacement, name_of_site: String) -> ParkingSiteView:
	var out := ParkingSiteView.new()
	out.key = "%s/%s" % [p.group, p.model]
	out.site = name_of_site
	out.name = p.model
	out.transform = p.transform
	out._half = GlbPlacement.bounds(p.footprint).size.length() * 0.5
	for place: Transform3D in ParkingDecks.things(out.key).get(MACHINE, []):
		out.machines.append(p.transform * place.origin)
	return out


func is_built() -> bool:
	return _content != null


## Loads or drops the inside for a camera at [param eye] (world).
func look_from(eye: Vector3) -> void:
	var gap := position.distance_to(eye) - _half
	if is_built():
		if gap > DROP_M:
			_drop()
	elif not _loading.is_empty():
		_wait()
	elif gap < SHOW_M:
		_request()


func _request() -> void:
	_loading.append(BuildingAssets.path(key))
	if ParkingModels.BELOW.has(key):
		_loading.append(BuildingAssets.path(ParkingModels.BELOW[key]))
	for file: String in _loading:
		ResourceLoader.load_threaded_request(file)


func _wait() -> void:
	for file: String in _loading:
		if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var scenes: Array[PackedScene] = []
	for file: String in _loading:
		scenes.append(ResourceLoader.load_threaded_get(file) as PackedScene)
	_loading.clear()
	build(scenes)


## Puts up the models [param scenes]: the site and what lies below it.
func build(scenes: Array[PackedScene]) -> void:
	_content = Node3D.new()
	add_child(_content)
	var groups := ParkingModels.signs(key)
	var lights: Array[Dictionary] = []
	for i: int in scenes.size():
		if scenes[i] == null:
			continue
		var root := scenes[i].instantiate() as Node3D
		groups.append_array(HouseList.read(GlbMeta.extras(root)))
		_take_rooms(root, i > 0, lights)
		root.free()
	groups = groups.filter(_keep)
	furniture = HouseFurniture.hang(groups, _content, lights)
	if furniture != null:
		furniture.far_max = PIECES_M
		furniture.reach = PIECES_M
		furniture.bodies = false
	show_state(free, up)
	built.emit()


## Rooms and lamps of the model [param root]; [param whole]: its shell too (what lies below the
## ground is no building of the city).
func _take_rooms(root: Node3D, whole: bool, lights: Array[Dictionary]) -> void:
	for n: Node in root.find_children("*", "Node3D", true, false):
		var part := String(n.name)
		var at := _place_of(n as Node3D, root)
		if part.contains(LIGHT):
			lights.append({"pos": at.origin})
			_content.add_child(_lamp(at.origin))
		var mi := n as MeshInstance3D
		if mi != null and part.contains(OWN_BOOM):
			_add_boom(ParkingBoom.of_part(mi, at), _gate_at(transform * at.origin))
		var shown := ROOMS.any(func(s: String) -> bool: return part.ends_with(s))
		if mi == null or not (shown or whole and _is_shell(part)):
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.transform = at
		copy.visibility_range_end = ROOM_M + _half
		_content.add_child(copy)


static func _is_shell(part: String) -> bool:
	return part.ends_with("_aussen") or part.contains("_aufzugtuer_")


static func _place_of(n: Node3D, root: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != root:
		out = (at as Node3D).transform * out
		at = at.get_parent()
	return out


static func _lamp(at: Vector3) -> OmniLight3D:
	var out := OmniLight3D.new()
	out.position = at
	out.light_color = NeonPalette.WINDOW_WARM
	out.light_energy = InteriorModel.SLOT_ENERGY * 2.0
	out.omni_range = InteriorModel.SLOT_RANGE * 2.0
	out.distance_fade_enabled = true
	out.distance_fade_begin = LIGHT_M
	out.distance_fade_length = LIGHT_M * 0.4
	return out


## Takes barriers, signals and signs with a number out of the list; true = ordinary furniture.
func _keep(g: Dictionary) -> bool:
	var part := str(g["teil"])
	var path := BuildingAssets.path(PROPS + part)
	if part.begins_with(HouseFurniture.BARRIER):
		return _take_booms(g, path)
	if part == SIGNAL_FREE:
		for xf: Transform3D in g["xfs"]:
			_signals.append(_signal(xf))
		return false
	if part.begins_with("park") and ResourceLoader.exists(path):
		_take_boards(g, path)
	return true


## False if all barriers of [param g] stand at a lane; the others only mark the height.
func _take_booms(g: Dictionary, path: String) -> bool:
	var rest: Array[Transform3D] = []
	for xf: Transform3D in g["xfs"]:
		var gate := _gate_at(transform * xf.origin)
		if gate < 0 or not ResourceLoader.exists(path):
			rest.append(xf)
			continue
		_add_boom(ParkingBoom.create(load(path) as PackedScene, xf), gate)
	g["xfs"] = rest
	return not rest.is_empty()


func _add_boom(boom: ParkingBoom, gate: int) -> void:
	boom.gate = gate
	_content.add_child(boom)
	booms.append(boom)


func _gate_at(at: Vector3) -> int:
	var best := -1
	var best_d := LANE_M
	for i: int in gates.size():
		if absf(gates[i].y - at.y) > 1.5:
			continue
		var d := Vector2(gates[i].x - at.x, gates[i].z - at.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func _take_boards(g: Dictionary, path: String) -> void:
	var root := (load(path) as PackedScene).instantiate()
	var raw: Variant = GlbMeta.extras(root).get("anzeige_json", "")
	root.free()
	for xf: Transform3D in g["xfs"]:
		var board := ParkingBoard.create(raw, xf)
		if board != null:
			_content.add_child(board)
			boards.append(board)


## Lane signal at [param xf]: green arrow and red cross, one of them shown.
func _signal(xf: Transform3D) -> Node3D:
	var out := Node3D.new()
	out.transform = xf
	for part: String in [SIGNAL_FREE, SIGNAL_SHUT]:
		var piece: InteriorPiece = null
		if InteriorPiece.exists(part):
			piece = load(InteriorPiece.path(part)) as InteriorPiece
		var mi := MeshInstance3D.new()
		mi.name = part
		if piece != null:
			mi.mesh = piece.near
			mi.material_override = InteriorPiece.material()
		mi.visibility_range_end = PIECES_M
		out.add_child(mi)
	_content.add_child(out)
	return out


## [param p_free] bays are left, [param p_up]: 1 per barrier that is up.
func show_state(p_free: int, p_up: Array) -> void:
	free = p_free
	up = p_up
	for boom: ParkingBoom in booms:
		boom.wanted = boom.gate < up.size() and int(up[boom.gate]) == 1
	for board: ParkingBoard in boards:
		board.visible = free >= 0
		board.show_free(free)
	for s: Node3D in _signals:
		(s.get_node(SIGNAL_FREE) as Node3D).visible = free != 0
		(s.get_node(SIGNAL_SHUT) as Node3D).visible = free == 0


func _drop() -> void:
	_content.queue_free()
	_content = null
	furniture = null
	booms.clear()
	boards.clear()
	_signals.clear()
