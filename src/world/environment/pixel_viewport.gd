@tool
class_name PixelViewport
extends Control
## Heart of the pixel look: renders the 3D world at low resolution and
## scales it up hard (nearest) to the window. The UI stays sharp.

@onready var _view: TextureRect = %View
@onready var _sub_viewport: SubViewport = %SubViewport
@onready var _scanlines: ColorRect = %Scanlines

var _scan_material: ShaderMaterial = null


## Assign the SubViewport texture and connect the size signals.
func _ready() -> void:
	_view.texture = _sub_viewport.get_texture()
	var mat: ShaderMaterial = _scanlines.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("line_color", NeonPalette.NIGHT_SKY)
		_scan_material = mat
	if Engine.is_editor_hint():
		return
	Settings.changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(_update_size)
	_update_size()


## Pass mouse and trackpad input on to the 3D world (zoom, rotate).
## A SubViewport under a Control gets no input otherwise.
func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		or event is InputEventMouseMotion
		or event is InputEventGesture
	):
		_sub_viewport.push_input(event)


## New render size when the graphics options changed.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_update_size()


## Computes the internal render size from window size and render height.
func _update_size() -> void:
	var window_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	_sub_viewport.size = SettingsOptions.render_size(
		Settings.data.graphics.render_height, window_size
	)
	_scanlines.visible = Settings.data.graphics.scanlines
	if _scan_material != null:
		_scan_material.set_shader_parameter("rows", float(_sub_viewport.size.y))


## Current internal render size of the SubViewport.
func get_render_size() -> Vector2i:
	return _sub_viewport.size
