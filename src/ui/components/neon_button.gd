@tool
class_name NeonButton
extends Button
## Menu entry in wayfinding style (bar on the left instead of a prefix) with a glow pulse;
## mouse hover grabs the focus.

const GLOW_FACTOR: float = 1.6
const PULSE_TIME: float = 0.12
## Left inner spacing when an icon is shown.
const ICON_INDENT: float = 30.0

## Line icon on the left ([NeonMenuIcon] id); empty = text only.
@export var icon_id: StringName = &""

var _normal_box: StyleBox = null
var _base_text: String = ""
var _tween: Tween
var _hover_sound: AudioStreamPlayer
var _click_sound: AudioStreamPlayer


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT


## Takes over the base text and connects the signals for focus and mouse hover.
func _ready() -> void:
	_base_text = text
	theme_type_variation = UiTheme.MENU_ENTRY
	if Engine.is_editor_hint():
		_dress.call_deferred()
		return
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	mouse_entered.connect(_on_mouse_entered)
	pressed.connect(_on_pressed_sound)
	_hover_sound = _make_player(SoundPaths.UI_HOVER)
	_click_sound = _make_player(SoundPaths.UI_CLICK)
	# Deferred: the menu sets its theme only after the children's _ready.
	_dress.call_deferred()


## Icon (if any), then the violet-to-blue glass instead of the theme boxes.
func _dress() -> void:
	if icon_id != &"":
		_add_icon()
	NeonMenuStyle.glassify(self)
	_normal_box = get_theme_stylebox("normal")


## Icon on the left and the text moved to make room for it.
func _add_icon() -> void:
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := get_theme_stylebox(state).duplicate() as StyleBox
		sb.content_margin_left = ICON_INDENT
		add_theme_stylebox_override(state, sb)
	var ic := NeonMenuIcon.new(icon_id, NeonPalette.UI_TEXT, 11.0, 1.2)
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 10.0
	ic.offset_right = 21.0
	ic.offset_top = -5.5
	ic.offset_bottom = 5.5
	add_child(ic)


## Sets the label.
func set_label(value: String) -> void:
	_base_text = value
	text = value


## Hover without focus grabs the focus; disabled buttons stay unfocused.
func _on_mouse_entered() -> void:
	if not disabled and not has_focus():
		grab_focus()


## Fokus: kurz aufleuchten.
func _on_focus_entered() -> void:
	# Godot only shows the focus style after keyboard input; the menu should always show
	# the selection, so the focus style replaces the base panel here.
	add_theme_stylebox_override("normal", get_theme_stylebox("focus"))
	add_theme_color_override("font_color", get_theme_color("font_focus_color"))
	if _hover_sound != null:
		_hover_sound.play()
	_pulse()


## Focus lost: takes the glow back.
func _on_focus_exited() -> void:
	if _normal_box != null:
		add_theme_stylebox_override("normal", _normal_box)
	else:
		remove_theme_stylebox_override("normal")
	remove_theme_color_override("font_color")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	modulate = Color.WHITE


## Discards the old pulse and fades from a bright modulate value to white.
func _pulse() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	modulate = NeonPalette.hdr(Color.WHITE, GLOW_FACTOR)
	_tween.tween_property(self, "modulate", Color.WHITE, PULSE_TIME * 2.0)


## Short sound player on the SFX bus.
func _make_player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path) as AudioStream
	player.bus = &"SFX"
	add_child(player)
	return player


## Click sound on press.
func _on_pressed_sound() -> void:
	_click_sound.play()
