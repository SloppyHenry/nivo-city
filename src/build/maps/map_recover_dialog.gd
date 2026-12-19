class_name MapRecoverDialog
extends PanelContainer
## After a crash: "Letzten Autosave laden?" with Ja / Nein (mouse, D-pad and A).

signal load_pressed(dir: String)

const FONT_SIZE := 8

var dir := ""


func _ready() -> void:
	theme = UiTheme.build()
	name = "WiederherstellenDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	add_child(box)
	var l := Label.new()
	l.name = "Frage"
	l.text = "Der Editor wurde nicht sauber beendet.\nLetzten Autosave laden?"
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	box.add_child(l)
	var row := HBoxContainer.new()
	row.name = "BtnZeile"
	box.add_child(row)
	_button(row, "BtnJa", "Autosave laden", func() -> void: load_pressed.emit(dir))
	_button(row, "BtnNein", "Nein", func() -> void: pass)


func open(autosave_dir: String) -> void:
	dir = autosave_dir
	show()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	BuildPad.focus_first.call_deferred(self)


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: visible = false)
	b.pressed.connect(cb)
	parent.add_child(b)
