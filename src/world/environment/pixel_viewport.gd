class_name PixelViewport
extends Control
## Herzstück des Pixel-Looks: rendert die 3D-Welt in niedriger Auflösung und
## skaliert sie hart (nearest) auf das Fenster hoch. Die UI bleibt scharf.

@onready var _view: TextureRect = %View
@onready var _sub_viewport: SubViewport = %SubViewport
@onready var _scanlines: ColorRect = %Scanlines

var _scan_material: ShaderMaterial = null


## Textur der SubViewport zuweisen und die Größen-Signale verbinden.
func _ready() -> void:
	_view.texture = _sub_viewport.get_texture()
	var mat: ShaderMaterial = _scanlines.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("line_color", NeonPalette.NIGHT_SKY)
		_scan_material = mat
	Settings.changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(_update_size)
	_update_size()


## Maus- und Trackpad-Eingaben an die 3D-Welt weiterreichen (Zoomen, Drehen).
## Eine SubViewport unter einem Control bekommt sonst keine Eingaben.
func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		or event is InputEventMouseMotion
		or event is InputEventGesture
	):
		_sub_viewport.push_input(event)


## Neue Rendergröße, wenn die Grafik-Optionen geändert wurden.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_update_size()


## Rechnet die interne Rendergröße aus Fenstergröße und Renderhöhe.
func _update_size() -> void:
	var window_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	_sub_viewport.size = SettingsOptions.render_size(
		Settings.data.graphics.render_height, window_size
	)
	_scanlines.visible = Settings.data.graphics.scanlines
	if _scan_material != null:
		_scan_material.set_shader_parameter("rows", float(_sub_viewport.size.y))


## Aktuelle interne Rendergröße der SubViewport.
func get_render_size() -> Vector2i:
	return _sub_viewport.size
