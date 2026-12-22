extends CanvasLayer
## Development aid: lays a reference picture from `tools/dev/referenz/` over the
## game to compare the UI 1:1. F9 cycles the pictures (and off), F10 the opacity,
## F11 swaps between "over" and "difference" view. Only in debug builds.

const DIR := "res://tools/dev/referenz"
const ALPHAS: Array[float] = [0.5, 0.25, 0.75, 1.0]

var _pics: Array[Texture2D] = []
var _index := -1
var _alpha := 0
var _rect: TextureRect
var _tag: Label


func _ready() -> void:
	layer = 127
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The pictures are not in the repository; without them there is nothing to show.
	var files := PackedStringArray()
	if DirAccess.dir_exists_absolute(DIR):
		files = DirAccess.get_files_at(DIR)
	for file: String in files:
		var path := DIR.path_join(file.trim_suffix(".import"))
		if file.ends_with(".import") and ResourceLoader.exists(path):
			_pics.append(load(path) as Texture2D)
	_rect = TextureRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	add_child(_rect)
	_tag = Label.new()
	_tag.position = Vector2(4.0, 2.0)
	_tag.add_theme_font_size_override("font_size", 7)
	_tag.visible = false
	add_child(_tag)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or _pics.is_empty():
		return
	match key.keycode:
		KEY_F9:
			_index = _index + 1 if _index + 1 < _pics.size() else -1
		KEY_F10:
			_alpha = (_alpha + 1) % ALPHAS.size()
		KEY_F11:
			var diff := _rect.material == null
			_rect.material = _difference() if diff else null
		_:
			return
	_refresh()


func _refresh() -> void:
	_rect.visible = _index >= 0
	_tag.visible = _rect.visible
	if _index < 0:
		return
	_rect.texture = _pics[_index]
	_rect.modulate.a = ALPHAS[_alpha]
	var mode := "Differenz" if _rect.material != null else "Overlay"
	_tag.text = (
		"Vorlage %d/%d · %d %% · %s (F9/F10/F11)"
		% [_index + 1, _pics.size(), roundi(ALPHAS[_alpha] * 100.0), mode]
	)


func _difference() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	return m
