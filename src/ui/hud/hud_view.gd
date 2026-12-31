class_name HudView
extends Control
## The in-game HUD. Draws the snapshot of [ClientState] in the style chosen in the settings
## (`display.hud_style`: Neon, Gedämpft, Schlicht) and swaps the style when that setting
## changes. Display only: everything comes from [ClientState].

## Seconds between refreshes for the shift countdown.
const REFRESH := 1.0
## Group of the HUD view, so other UIs (furnishing mode) show the same clock and date.
const GROUP := &"hud_view"
## Node name of the body's mouse menu buttons; pad mode swaps them for the [PadDock].
const MENU_BUTTONS := &"MenuButtons"

## The values shown last (see [method HudInfo.of]).
var info: Dictionary = {"shown": false}
## Tells whether the driven car is the player's own; the battery only shows then.
var own_car := Callable()
## [speed, top speed] of the driven car (m/s), for the [Speedometer].
var motion := Callable()

var _state: ClientState = null
var _style := -1
var _body: HudBody = null
var _dock: PadDock = null
## Pad mode shown last (-1 = not yet), see [PadMode].
var _pad := -1
var _left := 0.0
var _pos := Vector2.INF
var _lamp := OfferLamp.new()
var _driving := false
var _speedo: Speedometer = null
var _orders: Control = null


func _init() -> void:
	name = "HudView"
	add_to_group(GROUP)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	use_style(Settings.data.display.hud_style)


## The values shown by the HUD in [param tree] ({"shown": false} without one).
static func current_info(tree: SceneTree) -> Dictionary:
	var view := tree.get_first_node_in_group(GROUP) as HudView
	return {"shown": false} if view == null else view.info


## Shows snapshot [param state].
func show_state(state: ClientState) -> void:
	_state = state
	_refresh()


## The lamp at the orders button goes out while [param panel] (the orders menu) is open.
func watch_orders(panel: Control) -> void:
	_orders = panel
	panel.visibility_changed.connect(
		func() -> void:
			if panel.visible and _state != null:
				_refresh()
	)


## Switches to [param style] ([enum SettingsOptions.HudStyle]); same style: nothing happens.
func use_style(style: int) -> void:
	if style == _style and _body != null:
		return
	_style = style
	if _body != null:
		_body.queue_free()
	_body = body_for(style)
	add_child(_body)
	_add_speedometer(style)
	if _dock != null:
		_dock.queue_free()
	_dock = PadDock.new(HudLook.of(style), GameContext.net_mode != GameContext.Net.NONE)
	add_child(_dock)
	_pad = -1
	_body.show_info(info)
	_dock.show_lamp(bool(info.get("lamp", false)))
	if _pos != Vector2.INF:
		_body.show_pose(_pos)


## Player position ([signal PlayerModeSwitch.pose_changed]); the coordinates in the HUD.
func show_pose(pos: Vector2, _heading: float, mode: int) -> void:
	var driving: bool = (
		mode == PlayerModeSwitch.Mode.AUTO and own_car.is_valid() and bool(own_car.call())
	)
	if driving != _driving:
		_driving = driving
		if _state != null:
			_refresh()
	if _speedo != null:
		_speedo.driving = mode == PlayerModeSwitch.Mode.AUTO and bool(info.get("shown", false))
	if pos.distance_to(_pos) < 0.05:
		return
	_pos = pos
	if _body != null:
		_body.show_pose(pos)


func _add_speedometer(style: int) -> void:
	if _speedo != null:
		_speedo.queue_free()
	_speedo = Speedometer.new(HudLook.of(style))
	_speedo.motion = func() -> Vector2: return motion.call() if motion.is_valid() else Vector2.ZERO
	HudParts.pin(
		_speedo, Control.PRESET_BOTTOM_RIGHT, Vector2(HudBody.EDGE, -HudFramed.ABOVE_BUTTONS)
	)
	_speedo.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_speedo)


## A new body for [param style].
static func body_for(style: int) -> HudBody:
	return HudFramed.new(HudLook.of(style))


func _process(delta: float) -> void:
	_show_pad_mode()
	_left -= delta
	if _left <= 0.0:
		_left = REFRESH
		if not str(info.get("shift", "")).is_empty():
			_refresh()


## Pad mode: the [PadDock] replaces the mouse menu buttons (only while the HUD is shown).
func _show_pad_mode() -> void:
	var pad := int(PadMode.active())
	if pad == _pad or _body == null:
		return
	_pad = pad
	if _state != null:
		_refresh()
	_dock.visible = pad == 1 and _body.visible
	var buttons := _body.get_node_or_null(NodePath(MENU_BUTTONS)) as Control
	if buttons != null:
		buttons.visible = pad == 0
	if not _body.visible:
		_pad = -1


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		use_style(Settings.data.display.hud_style)


func _refresh() -> void:
	info = HudInfo.of(_state, LifeRules.unix_now())
	if info["shown"]:
		_lamp.show_offers(info["offers"], not str(info["goal"]).is_empty())
	if _orders != null and _orders.visible:
		_lamp.acknowledge()
	info["lamp"] = _lamp.is_lit()
	info["driving"] = _driving
	if _speedo != null:
		_speedo.show_car(info.get("car", {}) if _driving and info["shown"] else {})
	if _body != null:
		_body.show_info(info)
	if _dock != null:
		_dock.show_lamp(_lamp.is_lit())
