class_name HomeEditor
extends Node
## Apartment furnishing editor (opened at the wall panel inside your apartment with F / E).
## Owns the camera, the room visuals, the HUD ([HomeEditorDock]) and one tool per rail entry
## ([HomeTool]); input goes to the active tool ([HomeEditorInput]). Every change goes to the
## server as an action ([signal action_requested]) so all players see the same room; the
## state comes back through [method update_state], errors through [method show_error].

signal action_requested(action: Dictionary)
signal closed

var active := false
var ctx: HomeEditorCtx
var history := HomeEditorHistory.new()
var tool: HomeTool
var tool_id: StringName = &"select"
var tools: Dictionary = {}
var input := HomeEditorInput.new()
var pad := HomeEditorPad.new()
## Gives the own furniture storage (set by [HomeLink]).
var storage_source: Callable = func() -> Array: return []
var _avatar: AvatarController = null


func open(
	room: InteriorRoom, avatar: AvatarController, hud: CanvasLayer, state: Dictionary, cash: int
) -> void:
	if active or room == null or hud == null:
		return
	active = true
	_avatar = avatar
	ctx = HomeEditorCtx.new()
	ctx.room = room
	ctx.state = state.duplicate(true)
	ctx.cash = cash
	ctx.load_room(get_meta(&"rahmen", {}))
	room.set_ceiling_visible(false)
	if _avatar != null and _avatar.body != null:
		_avatar.body.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_scene(hud)
	ctx.set_storage(storage_source.call())
	_wire()
	_make_tools()
	history.clear()
	set_tool(&"select")
	ctx.cam.refresh_cut()
	_refresh()


func _build_scene(hud: CanvasLayer) -> void:
	ctx.cam = HomeEditorCamera.new()
	ctx.frame.add_child(ctx.cam)
	ctx.cam.setup(ctx.room, ctx.room_size, ctx.room_h, ctx.frame)
	ctx.cam.make_current()
	ctx.visuals = HomeEditorVisuals.new()
	ctx.frame.add_child(ctx.visuals)
	ctx.visuals.configure_grid(ctx.room_size, HomeEditorSnap.FLOOR_Y + (0.03 if ctx.house else 0.0))
	ctx.dock = HomeEditorDock.new()
	hud.add_child(ctx.dock)
	ctx.dock.set_title(HomeEditorItems.room_label(str(ctx.state.get("typ", ""))))
	ctx.dock.set_area(ctx.room_size.x * ctx.room_size.y)


func _wire() -> void:
	var d := ctx.dock
	d.tool_selected.connect(set_tool)
	d.item_chosen.connect(_on_item)
	d.item_hovered.connect(func(_t: StringName, key: String) -> void: tool.hover_item(key))
	d.wall_kind_chosen.connect(
		func(k: String) -> void: (tools[&"wand"] as HomeToolWall).set_kind(k)
	)
	d.undo_pressed.connect(undo)
	d.redo_pressed.connect(redo)
	d.done_pressed.connect(close)
	d.camera_pressed.connect(func(act: StringName) -> void: HomeEditorFx.camera(ctx, act))
	ctx.actions.connect(send)
	ctx.hint_changed.connect(_refresh_hint)
	ctx.selection_changed.connect(_on_selection)
	ctx.sell_wanted.connect(sell)
	ctx.store_wanted.connect(store)
	ctx.duplicate_wanted.connect(duplicate_selection)
	ctx.pipette_taken.connect(_take)
	if not history.changed.is_connected(_refresh):
		history.changed.connect(_refresh)
	input.editor = self
	pad.editor = self


func _make_tools() -> void:
	var place := HomeToolPlace.new(ctx)
	tools = {
		&"select": HomeToolSelect.new(ctx),
		&"moebel": place,
		&"deko": place,
		&"licht": place,
		&"wand": HomeToolWall.new(ctx),
		&"oeffnung": HomeToolOpening.new(ctx),
		&"flaeche": HomeToolSurface.new(ctx),
		&"pipette": HomeToolSell.new(ctx, true),
		&"verkaufen": HomeToolSell.new(ctx, false),
	}
	tool = tools[&"select"]


func close() -> void:
	if not active:
		return
	active = false
	tool.exit()
	ctx.visuals.marks.clear_outline()
	var room := ctx.room
	if room != null:
		room.set_ceiling_visible(true)
		HomeFurnishing.preview_surfaces(room, ctx.state)
		HomeWallCut.restore(room, ctx.room_h)
	if _avatar != null:
		if _avatar.body != null:
			_avatar.body.visible = true
		if _avatar.camera != null:
			_avatar.camera.make_current()
	ctx.cam.queue_free()
	ctx.visuals.queue_free()
	ctx.dock.queue_free()
	# Taking back at the same money only lasts while the editor is open.
	action_requested.emit({"art": "sitzung_ende"})
	closed.emit()


func show_error(text: String) -> void:
	if not active:
		return
	history.fail()
	ctx.dock.toast(text, true)
	HomeEditorFx.resync(ctx)
	tool.refresh()
	_refresh()


func update_state(state: Dictionary, cash: int) -> void:
	if not active:
		return
	var old := ctx.state
	ctx.state = state.duplicate(true)
	ctx.cash = cash
	ctx.set_storage(storage_source.call())
	var n := int(state.get("rev", 0)) - int(old.get("rev", 0))
	if n > 0:
		history.confirm(n, int(state.get("naechste_id", 0)))
		HomeEditorFx.after_change(ctx, old)
	ctx.selection.assign(
		ctx.selection.filter(func(u: String) -> bool: return not ctx.piece(u).is_empty())
	)
	if not ctx.wall_uid.is_empty() and HomeEditorPick.wall(ctx, ctx.wall_uid).is_empty():
		ctx.wall_uid = ""
	ctx.cam.refresh_cut()
	tool.refresh()
	_on_selection()


func set_tool(id: StringName) -> void:
	if not tools.has(id) or HomeEditorFx.keeps_off(ctx, id, tool_id):
		return
	if tool != null:
		tool.exit()
	if id != &"select":
		ctx.clear_selection()
	tool_id = id
	tool = tools[id]
	if ctx.dock.current_tool() != id:
		ctx.dock.set_tool(id)
	tool.enter("")
	_refresh()


func _on_item(tool_name: StringName, key: String) -> void:
	if tool_id != tool_name:
		set_tool(tool_name)
	tool.choose(key)


## Sends a step and records it for undo.
func send(acts: Array, undos: Array) -> void:
	for a: Dictionary in history.record(acts, undos):
		action_requested.emit(a)


func undo() -> void:
	if not _replay(history.undo()):
		var busy := history.waiting() > 0
		ctx.dock.toast("Einen Moment …" if busy else "Gerade nichts zum Rückgängigmachen")


func redo() -> void:
	_replay(history.redo())


func _replay(acts: Array) -> bool:
	if acts.is_empty():
		return false
	tool.cancel()
	for a: Dictionary in acts:
		action_requested.emit(a)
	return true


## Sells pieces (with what stands on them); undo buys them back at the same money.
func sell(uids: Array[String]) -> void:
	_deal(HomeEditorDeals.pieces(ctx, uids, "entfernen"))


## Puts pieces into the storage instead; undo places them again.
func store(uids: Array[String]) -> void:
	_deal(HomeEditorDeals.pieces(ctx, uids, "einlagern"))


func sell_wall() -> void:
	_deal(HomeEditorDeals.wall(ctx))


func _deal(step: Array) -> void:
	if not (step[0] as Array).is_empty():
		ctx.clear_selection()
		send(step[0], step[1])


func duplicate_selection() -> void:
	if ctx.selection.size() != 1:
		ctx.dock.toast("Mehrere kopieren: Alt gedrückt halten und ziehen")
		return
	_take(ctx.selection[0])


## Takes part, colour and turn of a placed piece into placing (pipette, Strg+D).
func _take(uid: String) -> void:
	var p := ctx.piece(uid)
	var t := HomeEditorItems.tool_of(ctx.def_of(str(p.get("teil", ""))))
	if p.is_empty() or t == &"oeffnung":
		return
	set_tool(t)
	(tool as HomeToolPlace).take_piece(p)


func _on_selection() -> void:
	HomeEditorFx.mark_selection(ctx)
	HomeEditorProps.show(
		ctx,
		{
			"turn": func() -> void: (tools[&"select"] as HomeToolSelect).turn_selection(1),
			"duplicate": duplicate_selection,
			"store": func() -> void: store(ctx.selection.duplicate()),
			"sell": _sell_selected,
			"color": func(f: String) -> void: _change(HomeEditorDeals.recolor(ctx, f)),
			"picture": func(m: String) -> void: _change(HomeEditorDeals.picture(ctx, m)),
			"deselect": ctx.clear_selection,
		}
	)
	_refresh()


func _sell_selected() -> void:
	if ctx.wall_uid.is_empty():
		sell(ctx.selection.duplicate())
	else:
		sell_wall()


func _change(step: Array) -> void:
	if not (step[0] as Array).is_empty():
		send(step[0], step[1])


func _refresh() -> void:
	if not active or tool == null:
		return
	ctx.dock.set_history(history.can_undo(), history.can_redo())
	_refresh_hint()


func _refresh_hint() -> void:
	var step := tool.step()
	var head := HomeEditorItems.tool_name(tool_id)
	ctx.dock.set_hint(
		head + " · " + HomeEditorHelp.keys_of(step),
		head + " · " + HomeEditorHelp.pad_of(step),
		tool.reason()
	)
	ctx.dock.set_money(ctx.cash, tool.cost(), tool.stored())


func _unhandled_input(event: InputEvent) -> void:
	if active and input.handle(event):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if active:
		pad.tick(delta)
