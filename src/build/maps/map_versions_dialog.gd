class_name MapVersionsDialog
extends PanelContainer
## "Ältere Stände …": the versions of the open map (time, reason, size, preview) and
## restoring one. Every row is a button (mouse, D-pad and A); restoring is reported through
## [signal restore_requested], the caller keeps a backup of the current state first.

signal restore_requested(dir: String)
signal closed

const FONT_SIZE := 8
const LIST_SIZE := Vector2(240.0, 150.0)
const PREVIEW_SIZE := Vector2(150.0, 94.0)

## Folder of the map whose versions are shown ([method MapAutosave.base_dir]).
var base := ""
var versions: Array[Dictionary] = []
var selected := -1

var _list: VBoxContainer
var _preview: TextureRect
var _hint: Label
var _restore: Button


func _ready() -> void:
	theme = UiTheme.build()
	name = "VersionenDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	add_child(box)
	_label(box, "Titel", "ÄLTERE STÄNDE")
	var main := HBoxContainer.new()
	box.add_child(main)
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollVersionen"
	scroll.custom_minimum_size = LIST_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.name = "ListeVersionen"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	main.add_child(scroll)
	_preview = TextureRect.new()
	_preview.name = "Vorschau"
	_preview.custom_minimum_size = PREVIEW_SIZE
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	main.add_child(_preview)
	_hint = _label(box, "Hinweis", "")
	var row := HBoxContainer.new()
	row.name = "BtnZeile"
	box.add_child(row)
	_restore = _button(row, "BtnWiederherstellen", "Wiederherstellen", _on_restore)
	_button(row, "BtnSchliessen", "Schließen", close)


func open(map_base: String) -> void:
	base = map_base
	refresh()
	show()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	BuildPad.focus_first.call_deferred(self)


func close() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	versions = MapVersions.list(base) if not base.is_empty() else []
	for c: Node in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	selected = -1
	_preview.texture = null
	_restore.disabled = true
	_hint.text = "Noch keine Sicherungen." if versions.is_empty() else "Stand wählen."
	for i: int in versions.size():
		var b := _button(_list, "Version_%d" % i, MapVersions.label(versions[i]), select.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL


func select(i: int) -> void:
	if i < 0 or i >= versions.size():
		return
	selected = i
	for c: Node in _list.get_children():
		(c as Control).modulate = Color(1.4, 1.4, 1.4) if c.get_index() == i else Color.WHITE
	var path := str(versions[i]["preview"])
	var img := Image.load_from_file(path) if not path.is_empty() else null
	_preview.texture = ImageTexture.create_from_image(img) if img != null else null
	_restore.disabled = false
	_hint.text = "Wiederherstellen sichert vorher den jetzigen Stand."


func _on_restore() -> void:
	if selected >= 0 and selected < versions.size():
		visible = false
		restore_requested.emit(str(versions[selected]["dir"]))


## D-pad in the list: one row per step.
func pad_move(dir: Vector2i) -> bool:
	if dir.y == 0 or versions.is_empty():
		return false
	var focused := get_viewport().gui_get_focus_owner()
	var at := focused.get_index() if focused != null and focused.get_parent() == _list else -1
	if at < 0 and dir.y > 0:
		return false
	var last := _list.get_child_count() - 1
	var next := last if at < 0 else clampi(at + dir.y, 0, last)
	if next == at:
		return false
	(_list.get_child(next) as Control).grab_focus()
	return true


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
