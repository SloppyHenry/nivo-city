class_name MenuCity
extends Control
## Lebendiger Menü-Hintergrund: die echte Stadt, in der die Kamera langsam durch
## die Straßen fliegt. Gerendert wird im Pixel-Look wie im Spiel.

## Seed für die Wahl der Menü-Runde.
const LOOP_SEED := 77
const PIXEL_VIEWPORT: PackedScene = preload("res://src/world/environment/pixel_viewport.tscn")

## Die Kamerafahrt.
var camera: CinematicCamera
## Straßen und Leben der Stadt hinter dem Menü (ohne Gebäude: deren Planung
## dauert noch über 30 s, siehe OFFENE_PUNKTE).
var streets: StreetBuilder
var life: CityLife


## Baut Viewport, Umgebung, Stadt und Kamera auf.
func _ready() -> void:
	if ServerArgs.requested():
		return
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
	scene3d.add_child(camera)
	streets = StreetBuilder.new()
	scene3d.add_child(streets)
	life = CityLife.new()
	scene3d.add_child(life)
	life.build(streets.graph, streets.plan, [] as Array[GlbPlacement], streets.lamp_layout)
	var rng := RandomNumberGenerator.new()
	rng.seed = LOOP_SEED
	var lanes := life.router.net.lane_indices()
	var start := lanes[rng.randi_range(0, lanes.size() - 1)]
	camera.follow_points(life.router.loop_points(start, life.router.goals[0]))
