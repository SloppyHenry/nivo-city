class_name BuildVisuals
extends RefCounted
## 3D-Ansicht des Bau-Modus (Fernstufe, Boden-Überlagerung), aus [BuildMode] ausgelagert.

var far_tiles: FarTiles
var far_streets: FarStreets
var stage := FarStage.new()
var overlay: GroundOverlay
var areas_on := false


func setup(scene: Node3D, map: MapData, life: CityLife, buildings: CityBuildings) -> void:
	far_tiles = FarTiles.new()
	BuildSceneNodes.add(scene, far_tiles, "FarTiles")
	far_tiles.build(buildings.placements)
	far_streets = FarStreets.new()
	BuildSceneNodes.add(scene, far_streets, "FarStreets")
	far_streets.build(map)
	stage.setup(buildings, life, far_tiles, far_streets)
	overlay = GroundOverlay.new()
	BuildSceneNodes.add(scene, overlay, "GroundOverlay")
	overlay.build(map)


func update(height: float) -> void:
	stage.update(height, true)


func set_visible(on: bool) -> void:
	overlay.visible = on


func toggle_areas() -> void:
	areas_on = not areas_on
	overlay.set_areas_visible(areas_on)


func reset() -> void:
	stage.reset()
