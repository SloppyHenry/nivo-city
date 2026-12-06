extends SceneTree
## Figure driver: points the camera at a group of citizens and saves
## screenshots to check the legibility of the figures.

const SHOT_DIR: String = ".tmp/shots/"
## Comparison images like in the look reference: the HUD stays away, otherwise it distorts the center.
const UI_LAYER_NAME: StringName = &"Hud"
## Frame from which the camera is pointed at the figures.
const AIM_FRAME: int = 30
## Frames for the first and the last screenshot (after the camera damping).
const FIRST_SHOT: int = 150
const LAST_SHOT: int = 260
## Frame from which the camera is pointed at a citizen with a dog.
const DOG_AIM: int = 200
## Search radius of the figures around the map center in m (new city: unlimited, nearest wins).
const SEARCH_RADIUS: float = 1.0e9
## Focus point above the figures' ground.
const LOOK_Y: float = 0.9
## Camera setting: yaw, pitch and distance in m.
const CAM_YAW: float = 0.6
const CAM_PITCH: float = 0.16
const CAM_DIST: float = 7.0

var _frames: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


## One frame: find figures, set camera, screenshot.
func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == AIM_FRAME:
		_hide_ui()
		_aim(_spawner(current_scene), _nearest_center(_spawner(current_scene)))
	if _frames == DOG_AIM:
		_aim(_spawner(current_scene), _dog_center(_spawner(current_scene)))
	if _frames == FIRST_SHOT:
		root.get_texture().get_image().save_png(SHOT_DIR + "figures_%d.png" % _frames)
	if _frames == LAST_SHOT:
		root.get_texture().get_image().save_png(SHOT_DIR + "dogs_%d.png" % _frames)
	return _frames > LAST_SHOT


## Points the camera at a focus point; the damping follows later.
func _aim(spawner: Node, center: Vector3) -> void:
	if spawner == null:
		return
	var cam: Node = current_scene.find_child("Camera3D", true, false)
	cam.set("yaw", CAM_YAW)
	cam.set("pitch", CAM_PITCH)
	cam.set("distance", CAM_DIST)
	cam.set("target", center)
	cam.set("_idle", -1000.0)
	print("FIGURES %d center %s" % [spawner.citizens.size(), center])


## Target of the nearest figure to the map center, slightly above the ground.
func _nearest_center(spawner: Node) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var best_dist: float = SEARCH_RADIUS
	for c: Node in spawner.citizens:
		var flat := Vector2(c.position.x, c.position.z)
		if flat.length() <= best_dist:
			best_dist = flat.length()
			best = c.position
	return Vector3(best.x, LOOK_Y, best.z)


## Target of the nearest citizen with a dog.
func _dog_center(spawner: Node) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var best_dist: float = SEARCH_RADIUS
	for c: Node in spawner.citizens:
		if c.get("dog") == null:
			continue
		var flat := Vector2(c.position.x, c.position.z)
		if flat.length() <= best_dist:
			best_dist = flat.length()
			best = c.position
	if best == Vector3.ZERO:
		print("DOGS none")
	return Vector3(best.x, LOOK_Y, best.z)


## Finds the CitizenSpawner in the city.
func _spawner(scene: Node) -> Node:
	if scene == null:
		return null
	return scene.find_child("Citizens", true, false)


## Hide the HUD from the screenshots; the layer doesn't hide children.
func _hide_ui() -> void:
	var hud: CanvasLayer = current_scene.find_child(UI_LAYER_NAME, true, false) as CanvasLayer
	if hud == null:
		return
	for child: Node in hud.get_children():
		var item: CanvasItem = child as CanvasItem
		if item != null:
			item.visible = false
