class_name InteriorGame
extends Node
## Interiors in the real game. Registers the city's enterable buildings
## with the [InteriorStreamer], gives the player walls and floors indoors
## ([InteriorBody]), opens the keypad in the elevator with the interact key
## and reports the location upward ([signal place_changed]).

## New location: {} outdoors, otherwise {"gebaeude": id, "stock": n}.
signal place_changed(place: Dictionary)
## The player uses the bathroom mirror ([HomeMirror]) to change the look.
signal look_wanted

## This close to a door or footprint the floor collision applies instead of the lots.
const NEAR_DOOR := 2.5
const SCAN_MS := 3000
## Largest distance between a model's origin and the middle of its footprint (m).
const HOUSE_REACH := 30.0
const HINT_LIFT: Array[String] = ["F: Tastenfeld", "X: Tastenfeld"]
const HINT_PANEL: Array[String] = [
	"Klick/Zahl: fahren · Pfeile: wählen · F/Esc: zurück",
	"Steuerkreuz: wählen · A: fahren · B/X: zurück",
]
const HINT_DOOR: Array[String] = ["F: Wohnung verlassen", "X: Wohnung verlassen"]
const HINT_DOWN: Array[String] = ["F: Mit dem Aufzug nach unten", "X: Mit dem Aufzug nach unten"]
const HINT_FLAT: Array[String] = ["F: Wohnung betreten", "X: Wohnung betreten"]
const HINT_MIRROR: Array[String] = ["F: Aussehen ändern", "X: Aussehen ändern"]
const HINT_EDITOR: Array[String] = ["F: Wohnung einrichten", "X: Wohnung einrichten"]

var streamer := InteriorStreamer.new()
var home := InteriorHome.new()
## True while the look editor of the mirror is open (the figure stands still).
var look_open := false
var editor := HomeEditor.new()
var flats := InteriorFlats.new()
var cash_source: Callable = func() -> int: return 0
var others: RemotePlayers = null
## The subway below the city; null without.
var metro: MetroWorld = null
## Concert arenas: large halls that always stand in the city, with floors of their own.
var halls: Array[ArenaHall] = []
var place: Dictionary = {}
var _modes: PlayerModeSwitch = null
var _avatar: AvatarController = null
var _hud: CanvasLayer = null
var _ids: Array[String] = []
var _by_id: Dictionary = {}
var _scan := InteriorCityScan.new()
var _buildings: Node = null
var _next_scan := 0
var _hint := Label.new()
var _prompt: ActionPrompt = null
var _panel_hints: HintBar = null
var _prompt_verb := ""
var _panel: InteriorLiftPanel = null
## Visible while the keypad is open: as a menu overlay it frees the mouse and stops the figure.
var _panel_lock := Control.new()
var _pending: Dictionary = {}


## [scene]: Scene3D of the world; [buildings]: the city; [hud]: for the hint.
func setup(scene: Node3D, buildings: Node, modes: PlayerModeSwitch, hud: CanvasLayer) -> void:
	_modes = modes
	streamer.name = "Innenraeume"
	streamer.loader.catalog = InteriorCatalog.load_file()
	StoreRooms.fix_doors(streamer.loader.catalog)
	scene.add_child(streamer)
	streamer.lift_arrived.connect(func(_s: int, _f: int) -> void: _close_panel())
	home.name = "Wohnung"
	add_child(home)
	home.setup(streamer, hud)
	home.house_ids = func(i: int) -> String: return _ids[i] if i >= 0 and i < _ids.size() else ""
	flats.name = "Wohnungen"
	add_child(flats)
	flats.setup(streamer, hud)
	flats.city = buildings
	editor.name = "WohnungsEditor"
	add_child(editor)
	_hud = hud
	_panel_lock.name = "TastenfeldSperre"
	_panel_lock.visible = false
	_panel_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_lock.add_to_group(MouseCapture.OVERLAY_GROUP)
	hud.add_child(_panel_lock)
	_buildings = buildings
	_hint.visible = false
	hud.add_child(_hint)
	_prompt = ActionPrompt.use_key("InteriorPrompt", func() -> String: return _prompt_verb)
	hud.add_child(_prompt)
	_panel_hints = HintBar.new(7, 8)
	_panel_hints.visible = false
	_panel_hints.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_panel_hints.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel_hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel_hints.offset_bottom = -46.0
	_panel_hints.set_text_hints(HINT_PANEL[0], HINT_PANEL[1])
	hud.add_child(_panel_hints)


## Registers a building if it is enterable; returns the location index (-1 otherwise).
func add_building(model_key: String, xf: Transform3D, buildings: Node = null) -> int:
	var cat := streamer.loader.catalog
	if not cat.has(model_key) or bool(cat.entry(model_key).get("instanz", false)):
		return -1
	var id := site_id(model_key, xf)
	var shell: InteriorCityShell = null
	if buildings != null:
		shell = InteriorCityShell.lazy(buildings, model_key, xf)
	if _by_id.has(id):
		_put_up(_by_id[id], xf, shell)
		return _by_id[id]
	while _ids.size() < streamer.site_count():
		_ids.append("")  # special locations (apartment) count with the streamer
	_ids.append(id)
	_by_id[id] = _ids.size() - 1
	var site := streamer.add_site(model_key, xf, shell)
	streamer.set_flag(site, "wohnung", home.is_entrance(model_key))
	if FlatDoors.is_house(cat.entry(model_key), model_key):
		streamer.set_flag(
			site, "haus", flats.house_doors.add(site, id, model_key, xf, cat.entry(model_key))
		)
	return site


## A known building that the terrain has lifted since: its interior and street door follow.
func _put_up(site: int, xf: Transform3D, shell: InteriorCityShell) -> void:
	if is_equal_approx(streamer.site_transform(site).origin.y, xf.origin.y):
		return
	streamer.set_flag(site, "xf", xf)
	flats.house_doors.follow(site, xf)
	if shell != null:
		streamer.set_flag(site, "shell", shell)
	if streamer.room_of(site) != null:
		streamer.room_of(site).transform = xf


## Registers the enterable buildings that are new in the city (it rebuilds after
## loading the map and in build mode, hence regularly).
func scan_city() -> void:
	if _buildings != null and is_instance_valid(_buildings):
		_scan.run(_buildings, streamer.loader.catalog, add_building)


## Id of a building on the map (model + position), also for the server.
static func site_id(model_key: String, xf: Transform3D) -> String:
	return "%s@%d,%d" % [model_key, roundi(xf.origin.x), roundi(xf.origin.z)]


## Id of the building nearest to [param p] ("" without buildings).
func _nearest_id(p: Vector3) -> String:
	var best := ""
	var best_d := INF
	for id: String in _ids:
		var at := id.get_slice("@", 1).split(",")
		if at.size() != 2:
			continue
		var d := Vector2(float(at[0]) - p.x, float(at[1]) - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = id
	return best


func site_count() -> int:
	return _ids.size()


## Building of house [param id]. The server names a house by the middle of its footprint, the
## game by the model's origin: without an exact match the nearest building of that model.
func site_of_house(id: String) -> int:
	if _by_id.has(id):
		return _by_id[id]
	var at := id.get_slice("@", 1).split(",")
	if at.size() != 2:
		return -1
	var best := -1
	var best_d := HOUSE_REACH
	for i: int in _ids.size():
		if _ids[i].get_slice("@", 0) != id.get_slice("@", 0):
			continue
		var p := streamer.site_transform(i).origin
		var d := Vector2(p.x - float(at[0]), p.z - float(at[1])).length()
		if d < best_d:
			best = i
			best_d = d
	return best


func _physics_process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _next_scan:
		_next_scan = Time.get_ticks_msec() + SCAN_MS
		scan_city()
	var avatar := _modes.avatar if _modes != null else null
	if not is_same(avatar, _avatar):  # `!=` takes a freed figure (now in a car) for null
		_attach(avatar)
	if _avatar == null:
		RevolvingDoors.focus = Vector3(INF, INF, INF)
		_set_place({})
		return
	if RevolvingDoors.nudge != Vector3.ZERO:
		_avatar.global_position += RevolvingDoors.nudge
		RevolvingDoors.nudge = Vector3.ZERO
	RevolvingDoors.focus = _avatar.global_position
	if not _pending.is_empty():
		_settle_pending()
	var fwd := Vector3(sin(_avatar.yaw), 0.0, cos(_avatar.yaw))
	if not flats.is_inside():  # no interiors of the city around an open apartment
		streamer.update(_avatar.position, fwd, Time.get_ticks_msec() / 1000.0)
	var at := _closest(_avatar.position, false)
	if others != null:
		others.ground_y = _avatar.position.y if at >= 0 or _in_flat() else 0.0
	RevolvingDoors.others = others.walkers() if others != null else PackedVector3Array()
	_show_hint(at)
	if metro != null and metro.walk.below():
		_set_place(metro.place())
	elif flats.is_inside():
		_set_place(flats.place())
	elif home.is_inside():
		_set_place(InteriorHome.PLACE.duplicate())
	elif at < 0:
		_set_place({})
	else:
		var room := streamer.room_of(at)
		_set_place({"gebaeude": _ids[at], "stock": room.floor_of(_avatar.position)})


## Hint: keypad open, in the cabin or at the apartment door.
func _show_hint(site: int) -> void:
	var texts: Array[String] = []
	if _panel != null:
		texts = HINT_PANEL
	elif home.is_inside() and not editor.active and home.at_door(_avatar.position):
		texts = HINT_DOWN if home.has_lift() else HINT_DOOR
	elif home.is_inside() and HomeMirror.near(get_tree(), _avatar.global_position) != null:
		texts = HINT_MIRROR
	elif (
		home.is_inside()
		and not editor.active
		and home.at_editor_trigger(_avatar.position, _avatar.yaw)
	):
		texts = HINT_EDITOR
	elif site >= 0 and _lift_of(site) >= 0:
		texts = HINT_LIFT
	elif site >= 0 and home.at_flat_door(site, _ids[site], _avatar.position):
		texts = HINT_FLAT
		home.preload_for(_ids[site])
	else:
		texts = flats.hint_here(site, _ids[site] if site >= 0 else "", _avatar.position)
	var can_show := (
		not texts.is_empty()
		and not home.busy
		and not editor.active
		and not flats.busy
		and not look_open
	)
	_panel_hints.visible = can_show and _panel != null
	if can_show and _panel == null:
		var pairs := KeyCap.split(texts[0])
		_prompt_verb = str(pairs[0][1]) if not pairs.is_empty() else texts[0]
	else:
		_prompt_verb = ""
	if not texts.is_empty() and str(_hint.get_meta("text", "")) != texts[0]:
		_hint.set_meta("text", texts[0])
		InputHint.attach(_hint, texts[0], texts[1])


func enter_saved(p: Dictionary) -> void:
	if metro != null and metro.enter_saved(p, _modes.avatar):
		return
	scan_city()
	if ServerPlace.is_home(p) and _modes.avatar != null:
		var house := str(p.get("haus", ""))
		var id := _nearest_id(_modes.avatar.global_position) if house.is_empty() else house
		var at := site_of_house(id)
		home.start_in(_modes.avatar, at, _ids[at] if at >= 0 else id)
		return
	var site: int = _by_id.get(str(p.get("gebaeude", "")), -1)
	if site < 0:
		return
	_pending = {"site": site, "stock": int(p.get("stock", 0))}
	streamer.request_floor(site, _pending["stock"])


func _settle_pending() -> void:
	var room := streamer.room_of(int(_pending["site"]))
	if room == null or _avatar == null:
		return
	var stock := int(_pending["stock"])
	if room.model.stair_levels() == 0 and room.current_floor != stock:
		return
	_avatar.position.y = room.to_global(Vector3(0, room.floor_y(stock), 0)).y
	_pending = {}


func _attach(avatar: AvatarController) -> void:
	_close_panel()
	_avatar = avatar
	InteriorHoist.figure = avatar
	if avatar != null:
		avatar.blocker = _block
		avatar.camera_clip = _clip
		avatar.swim.rim = _rim


func _block(from: Vector3, to: Vector3) -> Variant:
	if not _pending.is_empty() or home.busy or flats.busy:
		return from
	var below: Variant = null if metro == null or _in_flat() else metro.block(from, to)
	if below != null:
		return below
	if not _in_flat() and _closest(to, true) < 0 and _closest(from, true) < 0:
		if ArenaHall.at(halls, to) == null and not RideGround.has(to) and not RideGround.has(from):
			return null
	if streamer.is_riding() or _panel != null or editor.active or look_open:
		return from
	return InteriorBody.move(_avatar.get_world_3d().direct_space_state, from, to)


## Floor beside a basin in the house ([member AvatarSwim.rim]); null outdoors.
func _rim(at: Vector3) -> Variant:
	if _avatar == null or _closest(at, true) < 0:
		return null
	return InteriorBody.floor_at(_avatar.get_world_3d().direct_space_state, at, at.y)


func _clip(pivot: Vector3, at: Vector3) -> Vector3:
	if metro != null and metro.walk.below():
		return metro.clip(pivot, at)
	var site := _closest(pivot, true)
	if (
		not _in_flat()
		and site < 0
		and ArenaHall.at(halls, pivot) == null
		and not RideGround.has(pivot)
	):
		return at
	var cam := InteriorBody.clip_camera(_avatar.get_world_3d().direct_space_state, pivot, at)
	# An apartment has walls of its own; the street door of the house does not count there.
	return cam if _in_flat() or site < 0 else _keep_inside(site, pivot, cam)


func _keep_inside(site: int, pivot: Vector3, cam: Vector3) -> Vector3:
	var door := streamer.door_world(site)
	var out := streamer.door_outward(site)
	var dp := (pivot - door).dot(out)
	var dc := (cam - door).dot(out)
	return cam if dp >= -0.3 or dc <= -0.3 else pivot.lerp(cam, (-0.3 - dp) / (dc - dp))


func _closest(p: Vector3, near: bool) -> int:
	var best := -1
	var best_d := INF
	for i: int in streamer.loaded():
		if i >= _ids.size() or _ids[i].is_empty():
			continue
		var room := streamer.room_of(i)
		var d := streamer.door_distance(i, p)
		if (room.contains(p) or (near and (d <= NEAR_DOOR or room.at_entrance(p)))) and d < best_d:
			best = i
			best_d = d
	return best


func _lift_of(site: int) -> int:
	var room := streamer.room_of(site)
	return -1 if room == null else room.lift_at(room.to_local(_avatar.position))


func _set_place(p: Dictionary) -> void:
	if p != place:
		place = p
		place_changed.emit(p)


func _unhandled_input(event: InputEvent) -> void:
	if _panel != null:
		var view := _avatar.camera.get_viewport()
		if _panel.handle_input(event, InteriorLiftPanel.view_point(view, event)):
			get_viewport().set_input_as_handled()
		return
	if editor.active or look_open or _avatar == null or MouseCapture.blocked(get_tree()):
		return
	if _flat_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("interact"):
		return
	if home.is_inside():
		if home.at_door(_avatar.position):
			get_viewport().set_input_as_handled()
			home.leave(_avatar, home.entrance_door(_avatar.global_position))
		elif HomeMirror.near(get_tree(), _avatar.global_position) != null:
			get_viewport().set_input_as_handled()
			look_wanted.emit()
		elif home.at_editor_trigger(_avatar.position, _avatar.yaw):
			get_viewport().set_input_as_handled()
			editor.open(
				home.room(), _avatar, _hud, home.furnishing.state(), int(cash_source.call())
			)
		return
	var site := _closest(_avatar.position, false)
	if site >= 0 and _lift_of(site) >= 0:
		get_viewport().set_input_as_handled()
		_open_panel(site, _lift_of(site))
	elif site >= 0 and home.at_flat_door(site, _ids[site], _avatar.position):
		get_viewport().set_input_as_handled()
		home.go_home(_avatar, {"site": site}, _ids[site])


## House id of the player-apartment door at [param p] (in a building's hallway), "" if none.
func door_house(p: Vector3) -> String:
	var site := _closest(p, false)
	return _ids[site] if site >= 0 and home.at_flat_door(site, _ids[site], p) else ""


## The walking figure, null while driving (also right after getting in, when the freed figure
## has not been noticed here yet: a freed object equals null).
func avatar() -> AvatarController:
	return _avatar if is_instance_valid(_avatar) else null


func _in_flat() -> bool:
	return home.is_inside() or flats.is_inside()


## Keys F, E and R at an apartment door of a building or inside an apartment.
func _flat_input(event: InputEvent) -> bool:
	var site := _closest(_avatar.position, false)
	if site >= 0 and (_lift_of(site) >= 0 or home.at_flat_door(site, _ids[site], _avatar.position)):
		return false
	return flats.input(event, site, _ids[site] if site >= 0 else "", _avatar)


func _open_panel(site: int, lift: int) -> void:
	_panel = streamer.room_of(site).lifts[lift].panel
	var hoist := streamer.room_of(site).lifts[lift] as InteriorHoist
	if hoist != null:  # one sees the ride, so the keypad closes at once
		_panel.floor_chosen.connect(
			func(f: int) -> void:
				hoist.call_to(f)
				_close_panel.call_deferred()
		)
	else:
		_panel.floor_chosen.connect(
			func(f: int) -> void: streamer.ride_lift(site, lift, f, _avatar)
		)
	if not _panel.home_chosen.is_connected(_on_home):
		_panel.home_chosen.connect(_on_home.bind(site, lift))
	_panel.closed.connect(_on_panel_closed, CONNECT_ONE_SHOT)
	_panel.open(_avatar.camera.get_viewport())
	_panel_lock.visible = true
	_avatar.body.visible = false  # stands right in front of the keypad, otherwise in view


## Key W: ride to the own floor or straight into the apartment ([method HomeDoors.home_key]).
func _on_home(site: int, lift: int) -> void:
	if HomeDoors.home_key(home, streamer, site, lift, _avatar, _ids[site]):
		_close_panel()


func _close_panel() -> void:
	if _panel != null and _panel.is_open:
		_panel.close()
	_on_panel_closed()


## Only with an open panel: a figure being removed (getting in) must not take the camera.
func _on_panel_closed() -> void:
	if _panel == null:
		return
	for c: Dictionary in _panel.floor_chosen.get_connections():
		_panel.floor_chosen.disconnect(c["callable"])
	if _panel.closed.is_connected(_on_panel_closed):
		_panel.closed.disconnect(_on_panel_closed)
	_panel = null
	_panel_lock.visible = false
	if _avatar != null:
		_avatar.body.visible = true
		_avatar.camera.make_current()
