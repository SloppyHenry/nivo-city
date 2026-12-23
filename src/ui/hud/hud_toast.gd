class_name HudToast
extends PanelContainer
## Short notice over the running game: one line on the glass of the HUD at the top centre, below
## the car radio. Several notices stack instead of covering each other. Used for everything the
## game says in passing (saved, someone rings, music) so it always looks and sits the same.

const TOP := 50.0
const ROW_STEP := 24.0
const FADE := 0.4
const FONT_SIZE := 8

static var _active: Array[HudToast] = []

var _left := 0.0


func _init(toast_name: String) -> void:
	name = toast_name
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = TOP


func _exit_tree() -> void:
	_active.erase(self)


## Shows [param text] for [param seconds]; [param color] marks warnings.
func say(text: String, seconds: float, color: Color = NeonPalette.UI_TEXT) -> void:
	var label := HudParts.label(color, FONT_SIZE, false, true)
	label.text = text
	_show_content(label, seconds)


## Like [method say], with key prompts in the text ("Mia klingelt · T: Türöffner").
func say_keys(text: String, seconds: float) -> void:
	_show_content(KeyCap.row(text, FONT_SIZE), seconds)


func dismiss() -> void:
	visible = false
	_active.erase(self)


func _show_content(content: Control, seconds: float) -> void:
	HudParts.set_glass(
		self,
		HudLook.framed_of(Settings.data.display.hud_style),
		NeonMenuStyle.RADIUS_WINDOW,
		Vector2(8, 4)
	)
	for old: Node in get_children():
		if not old is NeonMenuBg:
			remove_child(old)
			old.queue_free()
	add_child(content)
	reset_size()
	_left = seconds
	visible = true
	modulate.a = 1.0
	if not _active.has(self):
		_active.append(self)


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	modulate.a = clampf(_left / FADE, 0.0, 1.0)
	offset_top = TOP + ROW_STEP * maxi(_active.find(self), 0)
	offset_bottom = offset_top + get_combined_minimum_size().y
	if _left <= 0.0:
		dismiss()
