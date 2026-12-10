class_name HudView
extends Control
## The in-game HUD. Draws the snapshot of [ClientState] in the style chosen in the settings
## (`display.hud_style`: Neon, Gedämpft, Schlicht) and swaps the style when that setting
## changes. Display only: everything comes from [ClientState].

## Seconds between refreshes for the shift countdown.
const REFRESH := 1.0

## The values shown last (see [method HudInfo.of]).
var info: Dictionary = {"shown": false}

var _state: ClientState = null
var _style := -1
var _body: HudBody = null
var _left := 0.0


func _init() -> void:
	name = "HudView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	use_style(Settings.data.display.hud_style)


## Shows snapshot [param state].
func show_state(state: ClientState) -> void:
	_state = state
	_refresh()


## Switches to [param style] ([enum SettingsOptions.HudStyle]); same style: nothing happens.
func use_style(style: int) -> void:
	if style == _style and _body != null:
		return
	_style = style
	if _body != null:
		_body.queue_free()
	_body = body_for(style)
	add_child(_body)
	_body.show_info(info)


## A new body for [param style].
static func body_for(style: int) -> HudBody:
	if style == SettingsOptions.HudStyle.SCHLICHT:
		return HudPlain.new()
	return HudFramed.new(HudLook.of(style))


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = REFRESH
		if not str(info.get("shift", "")).is_empty():
			_refresh()


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		use_style(Settings.data.display.hud_style)


func _refresh() -> void:
	info = HudInfo.of(_state, LifeRules.unix_now())
	if _body != null:
		_body.show_info(info)
