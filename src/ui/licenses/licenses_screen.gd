class_name LicensesScreen
extends Control
## Page "Mitwirkende & Lizenzen" in the look of the settings: pill tabs, the list of works on
## the left, details with links on the right. Opened from the main menu and the settings.

signal closed

const TITLE := "Mitwirkende & Lizenzen"
const ICONS: Dictionary[String, StringName] = {
	"projekt": &"skyline",
	"musik": &"play",
	"klaenge": &"speaker",
	"modelle": &"user",
	"schriften": &"picture",
	"software": &"cube",
}
const MISSING := "Die Angaben sind nicht verfügbar: Die Spielbibliothek fehlt."
## Held D-pad or stick: pause before the list runs on, then the time per line.
const REPEAT_DELAY := 0.35
const REPEAT_STEP := 0.05

var _sections: Array = []
var _current := 0
var _pills: Array[Button] = []
var _rows: Array[LicenseRow] = []
var _selected: LicenseRow = null
var _held := 0.0
var _panel: PanelContainer
var _body: HBoxContainer
var _scroll: ScrollContainer
var _list: VBoxContainer
var _detail: LicenseDetail
var _text_view: LicenseTextView


func _init() -> void:
	name = "LicensesScreen"
	theme = UiTheme.build()
	add_to_group(MouseCapture.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.offset_left = -235.0
	_panel.offset_top = -152.0
	_panel.offset_right = 235.0
	_panel.offset_bottom = 152.0
	_panel.add_theme_stylebox_override("panel", NeonMenuStyle.panel(9.0))
	add_child(_panel)
	NeonMenuStyle.glass_panel(_panel)


func _ready() -> void:
	_sections = LicenseRegister.sections()
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 5)
	_panel.add_child(layout)
	SettingsChrome.header(layout, TITLE, &"info").pressed.connect(close)
	_add_tabs(layout)
	_add_body(layout)
	layout.add_child(NeonMenuStyle.divider())
	var hints := HintBar.new(6, 8)
	hints.set_hints(
		[["Q/E", "Abschnitt"], ["↑/↓", "Auswahl"], ["Enter", "Öffnen"], ["Esc", "Zurück"]],
		[["LB/RB", "Abschnitt"], ["↑/↓", "Auswahl"], ["A", "Öffnen"], ["B", "Zurück"]]
	)
	layout.add_child(hints)
	if _sections.is_empty():
		_list.add_child(NeonMenuStyle.heading(MISSING))
		_detail.hide()
		return
	show_section(0)


## Next to the main menu buttons instead of centered (main menu only).
func dock_beside_menu() -> void:
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 150.0
	_panel.offset_top = 28.0
	_panel.offset_right = -20.0
	_panel.offset_bottom = -24.0


func _add_tabs(layout: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	layout.add_child(row)
	for i: int in _sections.size():
		var section: Dictionary = _sections[i]
		var b := NeonMenuStyle.icon_button(ICONS[section["id"]], str(section["titel"]))
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_section.bind(i))
		row.add_child(b)
		_pills.append(b)
	layout.add_child(NeonMenuStyle.divider())


func _add_body(layout: Control) -> void:
	_body = HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	layout.add_child(_body)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_body.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 1)
	_scroll.add_child(_list)
	_detail = LicenseDetail.new()
	_detail.text_wanted.connect(_show_text)
	_body.add_child(_detail)
	_text_view = LicenseTextView.new()
	_text_view.hide()
	_text_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_text_view)


## Fills the list with section [param index] and selects its first entry.
func show_section(index: int) -> void:
	_current = index
	_hide_text()
	SettingsChrome.mark_tabs(_pills, index)
	(_pills[0].get_parent() as Container).queue_sort()  # the marks change the pill widths
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	for group: Dictionary in _sections[index]["gruppen"]:
		var entries: Array = group["eintraege"]
		_list.add_child(NeonMenuStyle.heading("%s · %d" % [group["titel"], entries.size()]))
		for entry: Dictionary in entries:
			var row := LicenseRow.new(entry)
			row.focus_entered.connect(_select.bind(row))
			row.opened.connect(_enter_detail)
			_list.add_child(row)
			_rows.append(row)
	_link_rows()
	_scroll.scroll_vertical = 0
	if not _rows.is_empty():
		_rows[0].grab_focus()


## Up and down stay in the list; left does nothing, right leads to the detail buttons.
func _link_rows() -> void:
	for i: int in _rows.size():
		var row := _rows[i]
		row.focus_neighbor_left = NodePath(".")
		row.focus_neighbor_top = row.get_path_to(_rows[maxi(i - 1, 0)])
		row.focus_neighbor_bottom = row.get_path_to(_rows[mini(i + 1, _rows.size() - 1)])


func _select(row: LicenseRow) -> void:
	_selected = row
	_detail.show_entry(row.entry)
	_detail.link_focus(row)
	var buttons := _detail.buttons()
	var right: Control = row if buttons.is_empty() else buttons[0]
	row.focus_neighbor_right = row.get_path_to(right)
	if row == _rows[0]:
		_scroll.set_deferred(&"scroll_vertical", 0)  # the heading above it as well


func _enter_detail() -> void:
	var buttons := _detail.buttons()
	if not buttons.is_empty():
		buttons[0].grab_focus()


func _show_text(title: String, references: Array) -> void:
	_body.hide()
	_text_view.show()
	_text_view.show_text(title, LicenseRegister.text(references))


## Back from the license text to the list; false if none was open.
func _hide_text() -> bool:
	if not _text_view.visible:
		return false
	_text_view.hide()
	_body.show()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_tab_previous"):
		_step_section(-1)
	elif event.is_action_pressed("ui_tab_next"):
		_step_section(1)
	elif event.is_action_pressed("ui_cancel"):
		_back()
	else:
		return
	get_viewport().set_input_as_handled()


func _step_section(direction: int) -> void:
	if not _sections.is_empty():
		show_section(posmod(_current + direction, _sections.size()))


## One level up: license text, detail buttons, list, menu.
func _back() -> void:
	if _hide_text() or _detail.buttons().has(get_viewport().gui_get_focus_owner()):
		_selected.grab_focus()
	else:
		close()


## A held D-pad or stick runs through the long lists; the keyboard repeats by itself.
func _process(delta: float) -> void:
	var direction := int(signf(Input.get_axis("ui_up", "ui_down")))
	var index := _rows.find(get_viewport().gui_get_focus_owner() as LicenseRow)
	if direction == 0 or index < 0 or not PadMode.active():
		_held = 0.0
		return
	_held += delta
	if _held >= REPEAT_DELAY:
		_held -= REPEAT_STEP
		_rows[clampi(index + direction, 0, _rows.size() - 1)].grab_focus()


func close() -> void:
	closed.emit()
	queue_free()
