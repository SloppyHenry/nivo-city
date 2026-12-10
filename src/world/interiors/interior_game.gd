class_name InteriorGame
extends Node
## Interiors in the real game. Registers the city's enterable buildings
## with the [InteriorStreamer], gives the player walls and floors indoors
## ([InteriorBody]), opens the keypad in the elevator with the interact key
## and reports the location upward ([signal place_changed]).

## New location: {} outdoors, otherwise {"gebaeude": id, "stock": n}.
signal place_changed(place: Dictionary)

## This close to a door or footprint the floor collision applies instead of the lots.
const NEAR_DOOR := 2.5
const SCAN_MS := 3000
const HINT_KEYS := "F: Tastenfeld"
const HINT_PAD := "X: Tastenfeld"
const PANEL_KEYS := "Pfeile/WASD: wählen · Eingabe/Klick: fahren · F/Esc: zurück"
const PANEL_PAD := "Steuerkreuz: wählen · A: fahren · B/X: zurück"
const DOOR_KEYS := "F: Wohnung verlassen"
const DOOR_PAD := "X: Wohnung verlassen"

var streamer := InteriorStreamer.new()
var home := InteriorHome.new()
## Other players display: gets the floor height indoors.
var others: RemotePlayers = null
## Location of the figure, as last reported.
var place: Dictionary = {}
var _modes: PlayerModeSwitch = null
var _avatar: AvatarController = null
## Id per streamer index; "" for special locations.
var _ids: Array[String] = []
var _by_id: Dictionary = {}
var _scan := InteriorCityScan.new()
var _buildings: Node = null
var _next_scan := 0
var _hint := Label.new()
var _panel: InteriorLiftPanel = null
## Saved location whose floor is still loading: {site, stock}; the figure waits.
var _pending: Dictionary = {}


## [scene]: Scene3D of the world; [buildings]: the city; [hud]: for the hint.
func setup(scene: Node3D, buildings: Node, modes: PlayerModeSwitch, hud: CanvasLayer) -> void:
	_modes = modes
	streamer.name = "Innenraeume"
	streamer.loader.catalog = InteriorCatalog.load_file()
	scene.add_child(streamer)
	streamer.lift_arrived.connect(_on_lift_arrived)
	home.name = "Wohnung"
	add_child(home)
	home.setup(streamer, hud)
	_buildings = buildings
	_hint.visible = false
	_hint.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 80
	hud.add_child(_hint)


## Registers a building if it is enterable; returns the location index (-1 otherwise).
func add_building(model_key: String, xf: Transform3D, buildings: Node = null) -> int:
	var cat := streamer.loader.catalog
	if not cat.has(model_key) or bool(cat.entry(model_key).get("instanz", false)):
		return -1
	var id := site_id(model_key, xf)
	if _by_id.has(id):
		return _by_id[id]
	var shell: InteriorCityShell = null
	if buildings != null:
		shell = InteriorCityShell.lazy(buildings, model_key, xf)
	while _ids.size() < streamer.site_count():
		_ids.append("")  # special locations (apartment) count with the streamer
	_ids.append(id)
	_by_id[id] = _ids.size() - 1
	var site := streamer.add_site(model_key, xf, shell)
	streamer.set_home_key(site, home.is_entrance(model_key))
	return site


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


func _physics_process(_delta: float) -> void:
	if Time.get_ticks_msec() >= _next_scan:
		_next_scan = Time.get_ticks_msec() + SCAN_MS
		scan_city()
	var avatar := _modes.avatar if _modes != null else null
	if avatar != _avatar:
		_attach(avatar)
	if _avatar == null:
		RevolvingDoors.focus = Vector3(INF, INF, INF)
		_set_place({})
		return
	RevolvingDoors.focus = _avatar.global_position
	if not _pending.is_empty():
		_settle_pending()
	var fwd := Vector3(sin(_avatar.yaw), 0.0, cos(_avatar.yaw))
	streamer.update(_avatar.position, fwd, Time.get_ticks_msec() / 1000.0)
	var at := _where(_avatar.position)
	if others != null:
		others.ground_y = _avatar.position.y if at.x >= 0 or home.is_inside() else 0.0
	_show_hint(at.x)
	if home.is_inside():
		_set_place(InteriorHome.PLACE.duplicate())
	elif at.x < 0:
		_set_place({})
	else:
		var room := streamer.room_of(at.x)
		_set_place({"gebaeude": _ids[at.x], "stock": room.floor_of(_avatar.position)})


## Hint: keypad open, in the cabin or at the apartment door.
func _show_hint(site: int) -> void:
	var texts: Array[String] = []
	if _panel != null:
		texts = [PANEL_KEYS, PANEL_PAD]
	elif home.is_inside() and home.at_door(_avatar.position):
		texts = [DOOR_KEYS, DOOR_PAD]
	elif site >= 0 and _lift_of(site) >= 0:
		texts = [HINT_KEYS, HINT_PAD]
	_hint.visible = not texts.is_empty() and not home.busy
	if not texts.is_empty() and str(_hint.get_meta("text", "")) != texts[0]:
		_hint.set_meta("text", texts[0])
		InputHint.attach(_hint, texts[0], texts[1])


## Puts the figure at a saved location (after [method PlayerModeSwitch.put]).
func enter_saved(p: Dictionary) -> void:
	scan_city()
	if ServerPlace.is_home(p) and _modes.avatar != null:
		var house := str(p.get("haus", ""))
		if house.is_empty():
			house = _nearest_id(_modes.avatar.global_position)
		home.go_home(_modes.avatar, {}, house)
		return
	var site: int = _by_id.get(str(p.get("gebaeude", "")), -1)
	if site < 0:
		return
	_pending = {"site": site, "stock": int(p.get("stock", 0))}
	streamer.request_floor(site, _pending["stock"])


## Once the saved floor is ready, the figure stands on its floor.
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
	if avatar != null:
		avatar.blocker = _block
		avatar.camera_clip = _clip


## For [AvatarController.blocker]: indoors and at the door the floor collision applies.
func _block(from: Vector3, to: Vector3) -> Variant:
	if not _pending.is_empty() or home.busy:
		return from
	if not home.is_inside() and _near_room(to) < 0 and _near_room(from) < 0:
		return null
	if streamer.is_riding() or _panel != null:
		return from
	return InteriorBody.move(_avatar.get_world_3d().direct_space_state, from, to)


func _clip(pivot: Vector3, at: Vector3) -> Vector3:
	if not home.is_inside() and _near_room(pivot) < 0:
		return at
	var site := _near_room(pivot)
	var cam := InteriorBody.clip_camera(_avatar.get_world_3d().direct_space_state, pivot, at)
	return cam if site < 0 else _keep_inside(site, pivot, cam)


## Inside, the camera stays behind the door plane (not out in the street with a neon sign).
func _keep_inside(site: int, pivot: Vector3, cam: Vector3) -> Vector3:
	var door := streamer.door_world(site)
	var out := streamer.door_outward(site)
	var depth_pivot := (pivot - door).dot(out)
	var depth_cam := (cam - door).dot(out)
	if depth_pivot >= -0.3 or depth_cam <= -0.3:
		return cam
	return pivot.lerp(cam, (-0.3 - depth_pivot) / (depth_cam - depth_pivot))


## Location index whose loaded room (or door) [p] is in, otherwise -1.
func _near_room(p: Vector3) -> int:
	return _closest(p, true)


## (location, 0) if [p] is indoors, otherwise (-1, 0).
func _where(p: Vector3) -> Vector2i:
	return Vector2i(_closest(p, false), 0)


## Of overlapping buildings the one whose door is closest wins; [near]: door and entrance count.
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
	if _avatar == null or not event.is_action_pressed("interact"):
		return
	if home.is_inside():
		if home.at_door(_avatar.position):
			get_viewport().set_input_as_handled()
			home.leave(_avatar, home.entrance_door(_avatar.global_position))
		return
	var site := _where(_avatar.position).x
	if site < 0 or _lift_of(site) < 0:
		return
	get_viewport().set_input_as_handled()
	_open_panel(site, _lift_of(site))


func _open_panel(site: int, lift: int) -> void:
	_panel = streamer.room_of(site).lifts[lift].panel
	_panel.floor_chosen.connect(_on_floor_chosen.bind(site, lift))
	if not _panel.home_chosen.is_connected(_on_home):
		_panel.home_chosen.connect(_on_home.bind(site, lift))
	_panel.closed.connect(_on_panel_closed, CONNECT_ONE_SHOT)
	_panel.open(_avatar.camera.get_viewport())
	_avatar.body.visible = false  # stands right in front of the keypad, otherwise in view


func _on_floor_chosen(floor_index: int, site: int, lift: int) -> void:
	streamer.ride_lift(site, lift, floor_index, _avatar)


func _on_home(site: int, lift: int) -> void:
	_close_panel()
	home.go_home(_avatar, {"site": site, "lift": lift}, _ids[site])


func _on_lift_arrived(_site: int, _floor: int) -> void:
	_close_panel()


func _close_panel() -> void:
	if _panel != null and _panel.is_open:
		_panel.close()
	_on_panel_closed()


func _on_panel_closed() -> void:
	if _panel != null:
		for c: Dictionary in _panel.floor_chosen.get_connections():
			_panel.floor_chosen.disconnect(c["callable"])
		if _panel.closed.is_connected(_on_panel_closed):
			_panel.closed.disconnect(_on_panel_closed)
	_panel = null
	if _avatar != null:
		_avatar.body.visible = true
		_avatar.camera.make_current()
