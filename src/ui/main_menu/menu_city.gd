class_name MenuCity
extends Control
## Living menu background: the real city, with the camera flying slowly through
## the streets. Rendered in the pixel look like in the game.

## Seed for choosing the menu route.
const LOOP_SEED := 77
const PIXEL_VIEWPORT: PackedScene = preload("res://src/world/environment/pixel_viewport.tscn")

## Die Kamerafahrt.
var camera: CinematicCamera
## Streets, buildings and life of the city behind the menu.
var streets: StreetBuilder
var buildings: CityBuildings
var life: CityLife


## Builds viewport, environment, city and camera.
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
	buildings = CityBuildings.new()
	scene3d.add_child(buildings)
	life = CityLife.new()
	scene3d.add_child(life)
	life.build(streets.graph, streets.plan, buildings.placements, streets.lamp_layout)
	CityNeon.attach(scene3d, buildings.placements, life.lamps.budget)
	DensityControl.attach(life)
	camera.avoid = FootprintGrid.from([] as Array[PackedVector2Array], buildings.placements)
	var rng := RandomNumberGenerator.new()
	rng.seed = LOOP_SEED
	var lanes := life.router.net.lane_indices()
	var start := lanes[rng.randi_range(0, lanes.size() - 1)]
	camera.follow_points(life.router.loop_points(start, life.router.goals[0]))
	var ambience := DistrictAmbience.new()
	ambience.name = "Ambience"
	ambience.place = DistrictAmbience.Place.MENU
	add_child(ambience)
	ambience.setup(streets.plan, streets.ground, view)
