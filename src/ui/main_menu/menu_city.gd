class_name MenuCity
extends Control
## Living menu background: a few blocks from the heart of the city, with the camera flying
## slowly through the streets. Rendered in the pixel look like in the game. The blocks are a
## small map of their own: building the whole city took most of the start and gigabytes.

## Cut out of the big map by `tools/dev/karten/menu_map.py`.
const CITY := "res://resources/menu/city"
## Its houses, by `tools/dev/karten/menu_plan.gd`.
const PLAN := CITY + "/plan.json"
## Corners of the flight (xz): up Broadway, around the blocks east of it and back.
const CORNERS: Array[Vector2] = [
	Vector2(33.0, -44.0), Vector2(121.0, -220.0), Vector2(220.0, -220.0), Vector2(220.0, -44.0)
]
## Distance (m) of the waypoints between the corners, which rounds the turns.
const STEP := 22.0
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
	MapSource.active_dir = CITY
	MapSource.reset()
	_build()
	MapSource.active_dir = ""
	MapSource.reset()


## Closed waypoints of the flight.
static func route() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in CORNERS.size():
		var a := CORNERS[i]
		var b := CORNERS[(i + 1) % CORNERS.size()]
		var steps := roundi(a.distance_to(b) / STEP)
		for k: int in range(1, steps):
			out.append(a.lerp(b, float(k) / steps))
	return out


func _build() -> void:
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
	streets.name = "Streets"  # [CityLife] finds both by name
	scene3d.add_child(streets)
	buildings = CityBuildings.new()
	buildings.name = "Buildings"
	buildings.ready_plan = PLAN
	scene3d.add_child(buildings)
	life = CityLife.new()
	scene3d.add_child(life)
	life.build(streets.graph, streets.plan, buildings.placements, streets.lamp_layout)
	CityNeon.attach(scene3d, buildings.placements, life.lamps.budget)
	DensityControl.attach(life)
	camera.avoid = FootprintGrid.from([] as Array[PackedVector2Array], buildings.placements)
	camera.follow_points(route())
	var ambience := DistrictAmbience.new()
	ambience.name = "Ambience"
	ambience.place = DistrictAmbience.Place.MENU
	add_child(ambience)
	ambience.setup(streets.plan, streets.ground, view)
