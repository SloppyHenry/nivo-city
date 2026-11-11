class_name PixelViewport
extends Control
## Herzstück des Pixel-Looks: rendert die 3D-Welt in niedriger Auflösung und
## skaliert sie hart (nearest) auf das Fenster hoch. Die UI bleibt scharf.

@onready var _view: TextureRect = %View
@onready var _sub_viewport: SubViewport = %SubViewport


## Textur der SubViewport zuweisen und die Größen-Signale verbinden.
func _ready() -> void:
	_view.texture = _sub_viewport.get_texture()
	Settings.changed.connect(_on_settings_changed)
	get_viewport().size_changed.connect(_update_size)
	_update_size()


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


## Aktuelle interne Rendergröße der SubViewport.
func get_render_size() -> Vector2i:
	return _sub_viewport.size
