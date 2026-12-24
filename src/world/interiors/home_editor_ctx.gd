class_name HomeEditorCtx
extends RefCounted
## What the tools of the apartment editor share: room, camera, visuals, HUD, the last
## server state and the catalog. Tools ask here and send their actions up through
## [signal action]; the editor passes them to the server and keeps the history.

## Changes for the server, in order ([param undos]: counter actions in undo order,
## empty when the step cannot be undone).
signal actions(acts: Array, undos: Array)
## Strg+D on the selection (the editor switches to placing).
signal duplicate_wanted
## Pieces to sell (Entf, sell tool).
signal sell_wanted(uids: Array[String])
## Pieces to put into the furniture storage (with what stands on them).
signal store_wanted(uids: Array[String])
## Pipette took a piece: place more of it.
signal pipette_taken(uid: String)
## The tool's status hint changed.
signal hint_changed
## Selection changed (properties open or close).
signal selection_changed

var room: InteriorRoom
## Origin of the room's coordinates (the room centre) and parent of the furnishing: the
## room and its floor for the own home, an offset node in a bought apartment.
var frame: Node3D
var holder: Node3D
var cam: HomeEditorCamera
var visuals: HomeEditorVisuals
var dock: HomeEditorDock
var state: Dictionary = {}
var cash := 0
## Own furniture storage `[{teil, farbe, anzahl}]`: stored pieces are placed for free.
var storage: Array = []
var _storage_known := false
var defs: Dictionary = {}
var room_size := Vector2(5.0, 7.0)
var room_h := 2.6
## Height of the ceiling's underside, where hung pieces are fixed ([HomeCeiling]).
var ceiling_y := 2.65
var grid_on := true
## Alt held: no snapping.
var free := false
## Selected piece uids (the first one leads).
var selection: Array[String] = []
## Selected interior wall uid ("" = none).
var wall_uid := ""


func send(act: Dictionary, undo: Dictionary = {}) -> void:
	actions.emit([act], [] if undo.is_empty() else [undo])


func send_all(acts: Array, undos: Array) -> void:
	if not acts.is_empty():
		actions.emit(acts, undos)


func duplicate_selection() -> void:
	duplicate_wanted.emit()


func sell_selection() -> void:
	sell(selection.duplicate())


func sell(uids: Array[String]) -> void:
	if not uids.is_empty():
		sell_wanted.emit(uids)


func store(uids: Array[String]) -> void:
	if not uids.is_empty():
		store_wanted.emit(uids)


func take_piece(uid: String) -> void:
	pipette_taken.emit(uid)


## Local ray of a screen point: [origin, direction].
func ray(screen: Vector2) -> Array[Vector3]:
	var o := frame.to_local(cam.project_ray_origin(screen))
	var d := (room.global_basis.inverse() * cam.project_ray_normal(screen)).normalized()
	return [o, d]


## Local floor point under a screen point (null when the ray misses the floor).
func floor_point(screen: Vector2) -> Variant:
	var hit: Variant = cam.plane_hit(screen, frame.global_position.y + HomeEditorSnap.FLOOR_Y)
	return frame.to_local(hit as Vector3) if hit is Vector3 else null


func pieces() -> Array:
	return state.get("moebel", []) as Array


func piece(uid: String) -> Dictionary:
	for raw: Variant in pieces():
		if raw is Dictionary and str((raw as Dictionary).get("uid", "")) == uid:
			return raw as Dictionary
	return {}


func def_of(teil: String) -> Dictionary:
	return defs.get(teil, {}) as Dictionary


## Rendered node of a placed piece (null if not there).
func piece_node(uid: String) -> Node3D:
	if uid.is_empty() or holder == null:
		return null
	return holder.get_node_or_null("Einrichtung/Moebel_%s" % uid) as Node3D


static func pos_of(p: Dictionary) -> Vector3:
	return Vector3(float(p.get("x", 0.0)), float(p.get("y", 0.0)), float(p.get("z", 0.0)))


## Where the node of piece [param p] stands (hung lamps may have their origin lower).
static func node_pos(p: Dictionary) -> Vector3:
	return HomeCeiling.node_pos(str(p.get("teil", "")), pos_of(p))


## Action that puts piece [param p] (state entry) back as it is.
static func move_action(p: Dictionary) -> Dictionary:
	return {
		"art": "bewegen",
		"uid": str(p["uid"]),
		"x": float(p["x"]),
		"y": float(p["y"]),
		"z": float(p["z"]),
		"rot": int(p.get("rot", 0)),
		"farbe": str(p.get("farbe", "standard")),
		"wand": str(p.get("wand", "")),
		"motiv": str(p.get("motiv", "")),
	}


## Action that buys piece [param p] again where it stood.
static func place_action(p: Dictionary) -> Dictionary:
	var a := move_action(p)
	a.erase("uid")
	a["art"] = "setzen"
	a["teil"] = str(p["teil"])
	return a


## Checks [param acts] against the Rust rules on a copy of the state (nothing is sent):
## `{fehler, kosten, erstattung}`, fehler "" when everything would go through.
func check(acts: Array) -> Dictionary:
	return HomeRules.check(state, acts, cash, storage)


## Takes a new furniture storage; the catalog cards show the stock again.
func set_storage(list: Array) -> void:
	if _storage_known and list == storage:
		return
	_storage_known = true
	storage = list.duplicate(true)
	HomeEditorItems.set_storage(storage)
	if dock != null:
		dock.context.reload_all()


## Price of a catalog piece (0 if unknown).
func price_of(teil: String) -> int:
	return int(def_of(teil).get("preis", 0))


func select(uids: Array[String]) -> void:
	selection = uids
	wall_uid = ""
	selection_changed.emit()


## Selects one piece ("" = nothing).
func select_one(uid: String) -> void:
	var one: Array[String] = []
	if not uid.is_empty():
		one.append(uid)
	select(one)


func clear_selection() -> void:
	if selection.is_empty() and wall_uid.is_empty():
		return
	selection = []
	wall_uid = ""
	selection_changed.emit()


## Room size, height and the furniture catalog from the room model and [HomeRules].
## [param over] (a bought apartment): `{frame, size: Vector2, hoehe}` instead of the model.
func load_room(over: Dictionary = {}) -> void:
	frame = over.get("frame", room) as Node3D
	holder = over.get("frame", room.floor_node()) as Node3D
	if over.has("size"):
		room_size = over["size"]
		room_h = float(over.get("hoehe", 2.6))
	defs.clear()
	for raw: Variant in HomeRules.catalog().get("moebel", []):
		if raw is Dictionary:
			defs[str((raw as Dictionary)["id"])] = raw
	ceiling_y = HomeRules.ceiling_y(str(state.get("typ", "")))
	if room.model == null or over.has("size"):
		return
	var meta: Dictionary = room.model.room_meta
	var bw := float(meta.get("breite_m", 0.0))
	var td := float(meta.get("tiefe_m", 0.0))
	if bw > 0.4 and td > 0.4:
		room_size = Vector2(snappedf(bw - 0.2, 0.5), snappedf(td - 0.2, 0.5))
	else:
		var zellen: Variant = meta.get("zellen")
		if zellen is Array and (zellen as Array).size() == 2:
			room_size = Vector2(float(zellen[0]), float(zellen[1]))
	room_h = float(meta.get("hoehe_raum_m", 2.6))
