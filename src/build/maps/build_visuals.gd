class_name BuildVisuals
extends RefCounted
## Build mode 3D view (far stage, ground overlay), split out of [BuildMode].

var far_streets: FarStreets
var stage := FarStage.new()
var overlay: GroundOverlay


func setup(scene: Node3D, map: MapData, life: CityLife, buildings: CityBuildings) -> void:
	far_streets = FarStreets.new()
	BuildSceneNodes.add(scene, far_streets, "FarStreets")
	far_streets.build(map)
	stage.setup(buildings, life, far_streets)
	overlay = GroundOverlay.new()
	BuildSceneNodes.add(scene, overlay, "GroundOverlay")
	overlay.build(map)


func update(height: float) -> void:
	stage.update(height, true)


func set_visible(on: bool) -> void:
	overlay.visible = on


func reset() -> void:
	stage.reset()
