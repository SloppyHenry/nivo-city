class_name MenuCity
extends Control
## Lebendiger Menü-Hintergrund: die echte Stadt, in der die Kamera langsam durch
## die Straßen fliegt. Gerendert wird im Pixel-Look wie im Spiel.

const PIXEL_VIEWPORT: PackedScene = preload("res://src/world/environment/pixel_viewport.tscn")

## Die Kamerafahrt.
var camera: CinematicCamera
## Die Stadt hinter dem Menü.
var city: CityGenerator


## Baut Viewport, Umgebung, Stadt und Kamera auf.
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pixel: Control = PIXEL_VIEWPORT.instantiate() as Control
	add_child(pixel)
	var view: SubViewport = pixel.find_child("SubViewport", true, false) as SubViewport
	var scene3d := Node3D.new()
	scene3d.name = "Scene3D"
	view.add_child(scene3d)
	scene3d.add_child(NightEnvironment.new())
	camera = CinematicCamera.new()
	city = CityGenerator.new()
	city.city_built.connect(camera.follow_network)
	scene3d.add_child(camera)
	scene3d.add_child(city)
