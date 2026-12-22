class_name AreaBar
extends VBoxContainer
## Context bar of the zone, place and start tools: a row with modes and kinds, a row with the
## actions for the selection (only while something is selected), a name field and a status
## line. All actions are plain buttons, so the gamepad reaches them (D-pad down, then A).

signal name_submitted(text: String)

## Fifth item of a value with − and + ([ToolStepper]); its third item is the shown text.
const VALUE := &"wert"
const TIPS := {
	"Fertig": "Fläche schließen (Rechtsklick, Enter)",
	"Zurück": "Letzten Punkt zurück (Rücktaste)",
	"Drehen": "Um 45° drehen (R)",
}

var _top := HFlowContainer.new()
var _sel := HFlowContainer.new()
var _name := LineEdit.new()
var _status: Label
var _shown := ""


func _init(bar_name: String) -> void:
	name = bar_name
	visible = false


func _ready() -> void:
	add_theme_constant_override("separation", 2)
	for row: HFlowContainer in [_top, _sel]:
		row.add_theme_constant_override("h_separation", 2)
		row.add_theme_constant_override("v_separation", 2)
		add_child(row)
	_name.name = "Name"
	_name.placeholder_text = "Name"
	_name.custom_minimum_size = Vector2(70.0, 12.0)
	_name.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_SMALL)
	_name.max_length = MapAreaRules.MAX_TEXT
	_name.text_submitted.connect(_on_name)
	_name.focus_exited.connect(func() -> void: _on_name(_name.text))
	_status = NeonGlassStyle.lbl(self, "", 6, NeonPalette.UI_TEXT_DIM)
	_status.name = "Status"
	_status.visible = false


## Rebuilds the rows. Items: [name, text, active, Callable]; a Callable that is not valid makes a
## plain label, a fifth item (icon) an action button like in every tool bar.
## [param sel_name] is the selection's name (null: no selection, no name field).
func show_rows(top: Array, sel: Array, sel_name: Variant, status: String) -> void:
	if not is_inside_tree():
		await ready
	_fill(_top, top)
	_fill(_sel, sel)
	_sel.visible = not sel.is_empty()
	if sel_name == null and _name.get_parent() != null:
		_name.get_parent().remove_child(_name)
	if sel_name != null:
		if _name.get_parent() == null:
			_sel.add_child(_name)
		_sel.move_child(_name, -1)
		if not _name.has_focus():
			_name.text = str(sel_name)
		_shown = str(sel_name)
	set_status(status)


func set_status(text: String) -> void:
	if _status != null:
		_status.text = text
		_status.visible = not text.is_empty()  # an empty line would still take a row


## Puts the keyboard into the name field (gamepad: the "Name" button).
func focus_name() -> void:
	if _name.is_inside_tree():
		_name.grab_focus()


func _fill(row: HFlowContainer, items: Array) -> void:
	for c: Node in row.get_children():
		if c != _name:
			row.remove_child(c)
			c.queue_free()
	for it: Array in items:
		var cb: Callable = it[3]
		var node: Control
		if it.size() > 4 and it[4] == VALUE:
			node = ToolStepper.stepping(str(it[1]), str(it[2]), cb)
		elif it.size() > 4:
			node = ToolModes.action(it[4] as StringName, str(it[1]), str(TIPS.get(it[1], "")), cb)
		elif cb.is_valid():
			node = BuildDockLayout.chip(str(it[1]), bool(it[2]), cb)
		else:
			node = BuildDockLayout.label(
				row, str(it[1]), NeonMenuStyle.SIZE_SMALL, NeonPalette.MOON
			)
			node.get_parent().remove_child(node)
		node.name = str(it[0])
		row.add_child(node)


func _on_name(text: String) -> void:
	if text.strip_edges() == _shown:
		return
	_shown = text.strip_edges()
	name_submitted.emit(_shown)
