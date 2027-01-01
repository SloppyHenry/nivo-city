class_name HouseFurniture
extends Node3D
## Puts up the furniture list of one floor ([HouseList]) in an [InteriorRoom]. Same pieces of a
## cell are one MultiMesh, with the coarse stage further away and nothing beyond that. Pieces
## load in the background; what is near comes first, a few per frame, and cells far away wait
## until the player gets there. So a house may be full without a full floor being drawn.

## Up to here the near stage is drawn, measured from the edge of a cell (m).
const NEAR := 10.0
## Coarse stage: drawn as far as a piece is still this big (its size times this) (m).
const FAR_PER_SIZE := 45.0
const FAR_MIN := 18.0
const FAR_MAX := 60.0
## Pieces smaller than this have no coarse stage: they vanish where the near one ends (m).
const SMALL := 0.45
## Cells closer than this are put up (m).
const REACH := 65.0
## Time per frame for putting up (ms), and how often the waiting cells are sorted anew (s).
const BUDGET_USEC := 1500
const SORT_EVERY := 0.3
const LOADS := 6  # pieces loading at once
## Lights of the pieces; only those within [constant LIGHT_FADE] (m) are lit.
const MAX_LIGHTS := 48
const LIGHT_FADE := 9.0
## Brightness of a floor lamp in the models; a candle has less than half of it.
const LAMP_POWER := 1000.0
const LEAST_LIGHT := 0.25
## A lamp lights only if no other light is this close (m): about two per room, however many hang.
const LIGHT_GAP := 4.0
const LIGHT_GAP_UP := 2.0
## Outdoor models with an outline at body height ([SolidShapes]), by folder.
const OUTLINED: Array[String] = ["props/", "strasse/", "park/", "pflanzen/"]
## Nobody bumps into these: things on walls, wheel stops, rubble and the torn ceiling of a ruin.
const PASSABLE: Array[String] = [
	"wandleuchte_",
	"radstopper",
	"parkschild_",
	"parkanzeige_wand",
	"spursignal_",
	"nacht_dartscheibe",
	"ruine_lose_",
	"ruine_warte_decke",
]
## Of a barrier only box and foot block; the bar is the third piece of its outline.
const BARRIER := "parkschranke"
const BARRIER_PIECES := 2

static var _told: Dictionary = {}

## Cells put up / still waiting (pictures and tests).
var hung := 0
## Triangles of the near stages put up so far.
var triangles := 0
## Farthest a piece is drawn and put up (m); more for yards that are seen from the street.
var far_max := FAR_MAX
var reach := REACH
## Without bodies of their own where the grid of the city knows the pieces ([SolidWorld]).
var bodies := true
var _hides := false
var _hiders: Array[PieceOccluder] = []
var _waiting: Array[Dictionary] = []
var _pieces: Dictionary[String, InteriorPiece] = {}
var _loading: Dictionary[String, bool] = {}
var _shapes: Dictionary[String, BoxShape3D] = {}
## Places of the lights: first those the house has itself ([member _own_lights]).
var _lights := PackedVector3Array()
var _own_lights := 0
var _sort_in := 0.0


## New node with the [param groups] under [param parent], null without any. [param lights]: what
## the house lights itself ([InteriorLights]); [param in_room]: tall ones hide what is behind.
static func hang(
	groups: Array, parent: Node3D, lights: Array = [], in_room := false
) -> HouseFurniture:
	if groups.is_empty():
		return null
	var node := HouseFurniture.new()
	node.name = "Moebel"
	node._hides = in_room
	for l: Dictionary in lights:
		node._lights.append(l["pos"])
	node._own_lights = node._lights.size()
	var there: Dictionary[String, bool] = {}  # a full house has hundreds of cells, few kinds
	for g: Dictionary in groups:
		var part := str(g["teil"])
		if not there.has(part):
			there[part] = InteriorPiece.exists(part)
		if there[part]:
			node._waiting.append(g)
		else:
			_tell(part)
	parent.add_child(node)
	return node


func waiting() -> int:
	return _waiting.size()


## Whether everything within reach of the camera stands.
func is_ready_here() -> bool:
	return _waiting.is_empty() or float(_waiting[0].get("weit", 0.0)) > reach


func _process(delta: float) -> void:
	_sort_in -= delta
	if _sort_in <= 0.0:
		_sort_in = SORT_EVERY
		_sort()
	step(BUDGET_USEC)
	if _waiting.is_empty():
		set_process(not _hiders.is_empty())
		_pieces.clear()


## Puts up waiting cells for [param usec]; false when nothing is ready.
func step(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	var done := false
	var i := 0
	while i < _waiting.size():
		var g := _waiting[i]
		if float(g.get("weit", 0.0)) > reach:
			break
		var piece := _piece(str(g["teil"]))
		if piece == null:
			i += 1
			continue
		_waiting.remove_at(i)
		_put(g, piece)
		done = true
		if Time.get_ticks_usec() > until:
			break
	return done


## Nearest first; without a camera (tests) everything counts as near.
func _sort() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var at := to_local(cam.global_position)
	for h: PieceOccluder in _hiders:
		h.look(at)
	for g: Dictionary in _waiting:
		g["weit"] = at.distance_to(g["mid"])
	_waiting.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return float(a["weit"]) < float(b["weit"])
	)


## The loaded piece, or null while it is on its way.
func _piece(part: String) -> InteriorPiece:
	if _pieces.has(part):
		return _pieces[part]
	var file := InteriorPiece.path(part)
	if not _loading.has(part):
		if _loading.size() < LOADS:
			_loading[part] = true
			ResourceLoader.load_threaded_request(file)
		return null
	if ResourceLoader.load_threaded_get_status(file) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return null
	_loading.erase(part)
	_pieces[part] = ResourceLoader.load_threaded_get(file) as InteriorPiece
	if _pieces[part] == null:
		_tell(part)
		_pieces[part] = InteriorPiece.new()
	return _pieces[part]


func _put(g: Dictionary, piece: InteriorPiece) -> void:
	hung += 1
	triangles += piece.triangles * (g["xfs"] as Array).size()
	var xfs: Array[Transform3D] = g["xfs"]
	var size := piece.box.size
	var biggest := maxf(size.x, maxf(size.y, size.z))
	var cell := HouseList.CELL * 0.5
	# Ranges count from the middle: at the end of a bowling lane one still stands next to it.
	var ends := NEAR + cell + _beyond(biggest)
	var far_end := clampf(biggest * FAR_PER_SIZE, FAR_MIN, far_max)
	var near_end := ends if piece.far != null else far_end
	var hall := int(g.get(HallLights.FIELD, 0))
	var dead: bool = g.get(HouseList.DEAD, false)
	var plain := InteriorPiece.dead_material() if dead else HallLights.look(hall)
	if piece.near != null:
		_mesh(piece.near, plain, xfs, 0.0, near_end)
	for i: int in piece.extras.size():
		var look := piece.extra_material(i, str(g["motiv"]))
		look = InteriorPiece.without_power(look) if dead else LivePicture.of(look)
		_mesh(piece.extras[i], look, xfs, 0.0, near_end)
	if piece.far != null and biggest >= SMALL:
		_mesh(piece.far, plain, xfs, near_end, far_end)
	if _hides:
		var hidden := PieceHides.table().of(str(g["teil"]), piece)
		_hiders.append_array(PieceOccluder.hang(hidden, piece.box, xfs, far_end, self))
	var passable := PASSABLE.any(func(n: String) -> bool: return str(g["teil"]).begins_with(n))
	if bodies and piece.is_solid() and not passable:
		_solid(str(g["teil"]), piece, xfs)
	ClockHands.hang(str(g["teil"]), xfs, self)
	for xf: Transform3D in xfs if not dead else []:
		_light(piece, xf, g)


func _mesh(
	mesh: ArrayMesh, look: Material, xfs: Array[Transform3D], from: float, to: float
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = from
	node.visibility_range_end = to
	node.ignore_occlusion_culling = true
	add_child(node)


## One box per piece, as with the furniture of an apartment ([HomeFurnishing]); outdoor models
## block with their outline, so nobody bumps into the arm of a street lamp, a few with their own
## boxes ([PieceBlocks]).
func _solid(part: String, piece: InteriorPiece, xfs: Array[Transform3D]) -> void:
	var boxes := PieceBlocks.of(part)
	if boxes.is_empty():
		boxes = outline(part)
	if boxes.is_empty():
		boxes.append(piece.box)
	var body := StaticBody3D.new()
	for i: int in boxes.size():
		var key := "%s/%d" % [part, i]
		if not _shapes.has(key):
			_shapes[key] = BoxShape3D.new()
			_shapes[key].size = boxes[i].size
		for xf: Transform3D in xfs:
			var owner_id := body.create_shape_owner(body)
			body.shape_owner_add_shape(owner_id, _shapes[key])
			body.shape_owner_set_transform(owner_id, xf.translated_local(boxes[i].get_center()))
	add_child(body)


## Boxes of an outdoor model from its outline, empty for all others.
static func outline(part: String) -> Array[AABB]:
	var out: Array[AABB] = []
	for folder: String in OUTLINED:
		var s := SolidShapes.of(folder + part)
		var count := (s.size() - 1) / 4
		if part.begins_with(BARRIER):
			count = mini(count, BARRIER_PIECES)
		for i: int in count:
			var half := Vector2(s[i * 4 + 3], s[i * 4 + 4])
			if is_zero_approx(half.y):
				half.y = half.x
			var from := Vector3(s[i * 4 + 1] - half.x, 0.0, s[i * 4 + 2] - half.y)
			out.append(AABB(from, Vector3(half.x * 2.0, s[0], half.y * 2.0)))
		if not out.is_empty():
			break
	return out


## How much further a piece of the length [param size] reaches than its cell (m).
static func _beyond(size: float) -> float:
	return maxf(size - HouseList.CELL, 0.0) * 0.5


func _light(piece: InteriorPiece, xf: Transform3D, g: Dictionary) -> void:
	for i: int in piece.light_at.size():
		var at := xf * piece.light_at[i]
		# A lamp standing in the room lights beside the ceiling light, one on the ceiling does not.
		if _lights.size() - _own_lights >= MAX_LIGHTS or _is_lit(at, piece.is_mounted()):
			continue
		_lights.append(at)
		var light := OmniLight3D.new()
		light.position = at
		light.light_color = piece.light_color[i]
		var share := clampf(piece.light_power[i] / LAMP_POWER, LEAST_LIGHT, 1.0)
		light.light_energy = InteriorModel.SLOT_ENERGY * share
		light.omni_range = InteriorModel.SLOT_RANGE * sqrt(share)
		light.distance_fade_enabled = true
		light.distance_fade_begin = LIGHT_FADE + _beyond(piece.box.get_longest_axis_size()) * 2.0
		light.distance_fade_length = LIGHT_FADE * 0.5
		if int(g.get(HallLights.FIELD, 0)) > 0:
			HallLights.join(light, g)
		add_child(light)


func _is_lit(at: Vector3, by_the_house: bool) -> bool:
	for i: int in range(0 if by_the_house else _own_lights, _lights.size()):
		var way := _lights[i] - at
		if absf(way.y) < LIGHT_GAP_UP and Vector2(way.x, way.z).length() < LIGHT_GAP:
			return true
	return false


## A piece the game lacks: its place stays empty, said once.
static func _tell(part: String) -> void:
	if not _told.has(part):
		_told[part] = true
		push_warning("Möbel fehlt im Spiel: %s" % part)
