class_name HouseHome
extends Node
## Houses that are sold whole and bring their own rooms ([method HomeRules.house_storeys]): one
## walks in like into a shop. Every storey is a furnishing of its own in the server's state; the
## pieces of the owner stand in the room for everybody. E at the street door buys or lets the
## house, inside it furnishes the storey the owner is on ([HouseStage] shows it cut open); F stays
## with the seats and beds of the house.

## [param owner]: whose furnishing of the storey [param address].
signal fetch_wanted(address: String, owner: String)

const VERB := "Stockwerk einrichten"
## The rooms are put up when the door is this close (m).
const NEAR := 14.0
## This close to the street door the key is for the house as a whole (m).
const DOOR := 2.0
## Houses beside a storey being furnished would stand in front of the camera (m).
const BESIDE := 9.0

var interiors: InteriorGame
var hud: CanvasLayer
var cash_source: Callable = func() -> int: return 0
## The own pets (`state.pets.liste`); those at home live on the ground floor.
var pets_source: Callable = func() -> Array: return []
## House shown at the moment, "" without one.
var address := ""
## Address of a storey -> the server's state.
var states: Dictionary = {}
## Storey in the editor, "" while it is closed.
var edited := ""
var hint: ActionPrompt
var _verb := ""
var _at_door := false
var _site := -1
var _owner := ""
## Whether the figure was in the house a moment ago.
var _in := false
var _storeys: Array = []
## The floor the pieces hang on; another one after the house was loaded again.
var _floor: Node3D
var _shown: Dictionary[String, HomeFurnishing] = {}
var _stage: InteriorRoom
var _beside: InteriorCityShell
var _stage_look := HomeFurnishing.new()


func _init() -> void:
	name = "HausEinrichtung"
	hint = ActionPrompt.new()
	hint.name = "HausEinrichtenHinweis"
	hint.keys = "E"
	hint.text_source = func() -> String: return _verb
	_stage_look.pieces_only = true


## Connects the houses of [param game] to [param client].
static func wire(game: InteriorGame, client: GameClient, on: Node) -> HouseHome:
	var h := HouseHome.new()
	h.interiors = game
	h.hud = on as CanvasLayer
	h.cash_source = func() -> int: return client.state.cash
	h.pets_source = func() -> Array: return client.state.pets.get("liste", [])
	game.add_child(h)
	(on if on != null else game).add_child(h.hint)
	client.taxi_answered.connect(h.take)
	h.fetch_wanted.connect(
		func(storey: String, owner: String) -> void:
			client.request(
				func(id: int, me: String) -> Dictionary:
					var msg := HomeMessage.fetch(id, me, owner)
					msg["adresse"] = storey
					return msg
			)
	)
	game.editor.closed.connect(h.close)
	return h


## What the owner reads who walks in for the first time since the house has its new rooms.
static func news(d: Dictionary, locale := "") -> String:
	var lang := locale if not locale.is_empty() else TranslationServer.get_locale()
	var count := int(d.get("moebel", 0))
	if lang.to_lower().begins_with("en"):
		var stored := " Your furniture (%d) is in your storage." % count if count > 0 else ""
		return "Your house has new, furnished rooms." + stored
	var text := " Deine Möbel (%d) liegen im Möbellager." % count if count > 0 else ""
	return "Dein Haus hat neue, eingerichtete Räume." + text


func editing() -> bool:
	return not edited.is_empty()


func edited_type() -> String:
	return str((states.get(edited, {}) as Dictionary).get("typ", ""))


## A `wohnung_stand` for a storey of the house shown.
func take(msg: Dictionary) -> void:
	var storey := str(msg.get("adresse", ""))
	if str(msg.get("typ", "")) != HomeMessage.WOHNUNG_STAND or _index(storey) < 0:
		return
	states[storey] = msg["stand"]
	_hang(storey)
	if storey == edited:
		_show_stage()
		interiors.editor.update_state(states[storey], int(cash_source.call()))
	if msg.get("neue_raeume") is Dictionary:
		interiors.flats.show_message(news(msg["neue_raeume"]))


func _physics_process(_delta: float) -> void:
	_verb = ""
	if editing():
		return
	var av := interiors.avatar()
	_look_around(av)
	var room := interiors.streamer.room_of(_site) if _site >= 0 else null
	if room == null or av == null:
		return
	if room.floor_node() != _floor:
		_floor = room.floor_node()
		for storey: String in states:
			_hang(storey)
	var mine: bool = not _owner.is_empty() and _owner == interiors.flats.my_id
	var inside := room.contains(av.position)
	if inside and not _in and not mine:  # changes only reach those inside
		_fetch()
	_in = inside
	var door := interiors.streamer.door_world(_site)
	var near := Vector2(door.x - av.position.x, door.z - av.position.z).length() < DOOR
	_at_door = near and not inside and absf(av.position.y - door.y) < 1.5
	if _at_door:
		_verb = str(FlatInfo.main_action(interiors.flats.info_of(address)).get("text", ""))
	elif mine and inside and states.has(_storey_of(room, av)):
		_verb = VERB


## The nearest loaded house one walks into, and whose furniture stands there.
func _look_around(av: AvatarController) -> void:
	var best := -1
	var far := NEAR
	for i: int in interiors.streamer.loaded() if av != null else PackedInt32Array():
		var room := interiors.streamer.room_of(i)
		var d := interiors.streamer.door_distance(i, av.position)
		d = 0.0 if room.contains(av.position) else d
		if d < far and not interiors.flats.house_doors.open_address(i).is_empty():
			best = i
			far = d
	if best != _site:
		_leave()
		_site = best
		address = interiors.flats.house_doors.open_address(best)
		_storeys = HomeRules.house_storeys(address) if best >= 0 else []
	if _site < 0:
		return
	var flats := interiors.flats
	var house := address.get_slice("#", 0)
	if not flats.houses.has(house):
		flats.houses[house] = {}
		flats.house_wanted.emit(house)
	var info := flats.info_of(address)
	var lives: bool = str(info.get("stand", "")) in ["selbst", "leer"]
	var sold: bool = info.get("wer") in [FlatInfo.MINE, FlatInfo.OTHER]
	var who := str(info.get("besitzer_id", "")) if sold and lives else ""
	if who != _owner:
		_clear()
		_owner = who
		_fetch()


func _fetch() -> void:
	for s: Dictionary in _storeys if not _owner.is_empty() else []:
		fetch_wanted.emit(str(s["adresse"]), _owner)


func _leave() -> void:
	_in = false
	_clear()
	_owner = ""
	_floor = null
	address = ""


func _clear() -> void:
	states.clear()
	for look: HomeFurnishing in _shown.values():
		look.clear()
	_shown.clear()


func _index(storey: String) -> int:
	for i: int in _storeys.size():
		if str(_storeys[i]["adresse"]) == storey:
			return i
	return -1


static func _level(room: InteriorRoom, av: AvatarController) -> int:
	return room.floor_of(av.position)


func _storey_of(room: InteriorRoom, av: AvatarController) -> String:
	var i := clampi(_level(room, av), 0, _storeys.size() - 1)
	return str(_storeys[i]["adresse"])


## The pieces of [param storey] in the walk-in room.
func _hang(storey: String) -> void:
	var room := interiors.streamer.room_of(_site) if _site >= 0 else null
	if room == null or room.floor_node() == null:
		return
	if not _shown.has(storey):
		_shown[storey] = HomeFurnishing.new()
		_shown[storey].pieces_only = true
	_shown[storey].apply(room, states[storey], _frame(room, storey))
	if storey == address and _owner == interiors.flats.my_id:
		HomePets.show(_frame(room, storey), states[storey], pets_source.call())


## Node at the middle of the rooms of [param storey], the origin of its furnishing.
func _frame(room: InteriorRoom, storey: String) -> Node3D:
	var label := "Stockwerk%d" % _index(storey)
	var node := room.floor_node().get_node_or_null(label) as Node3D
	if node == null:
		var at: Array = _storeys[_index(storey)]["ort"]
		node = Node3D.new()
		node.name = label
		node.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
		room.floor_node().add_child(node)
	return node


func _unhandled_input(event: InputEvent) -> void:
	if _verb.is_empty() or not event.is_action_pressed(hint.action):
		return
	get_viewport().set_input_as_handled()
	if _at_door:
		interiors.flats.key("E", {"adresse": address, "offen": true}, interiors.avatar())
	else:
		open_editor()


## Furnishing the storey the figure is on.
func open_editor() -> void:
	var room := interiors.streamer.room_of(_site) if _site >= 0 else null
	var av := interiors.avatar()
	if room == null or av == null or editing() or interiors.editor.active:
		return
	edited = _storey_of(room, av)
	if not states.has(edited):
		edited = ""
		return
	var i := _index(edited)
	var s: Dictionary = _storeys[i]
	_stage = HouseStage.build(room, i, float(s["ort"][1]) + HomeEditorSnap.FLOOR_Y)
	room.get_parent().add_child(_stage)
	room.visible = false
	var box := room.model.bounds
	_beside = InteriorCityShell.reaching_into(
		interiors.flats.city, room.transform, box.grow(BESIDE)
	)
	_beside.set_shown(false)
	_show_other_rooms(false)
	_show_stage()
	var editor := interiors.editor
	var size := Vector2(float(s["breite"]), float(s["tiefe"]))
	var over := {"frame": _frame(_stage, edited), "size": size, "hoehe": float(s["hoehe"])}
	editor.set_meta(&"rahmen", over.merged({"haus": true}))
	editor.open(_stage, av, hud, states[edited], int(cash_source.call()))
	editor.remove_meta(&"rahmen")


## The rooms of the houses next door stand there without their walls meanwhile.
func _show_other_rooms(on: bool) -> void:
	for i: int in interiors.streamer.loaded():
		if i != _site:
			interiors.streamer.room_of(i).visible = on


func _show_stage() -> void:
	_stage_look.edited = true
	_stage_look.apply(_stage, states[edited], _frame(_stage, edited))


## The editor closed: back to the room one walks through.
func close() -> void:
	if not editing():
		return
	_stage_look.clear()
	_stage.queue_free()
	_stage = null
	_beside.set_shown(true)
	_beside = null
	_show_other_rooms(true)
	var room := interiors.streamer.room_of(_site) if _site >= 0 else null
	if room != null:
		room.visible = true
		_hang(edited)
	edited = ""
