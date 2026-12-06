extends SceneTree
## Camera driver: load the world, set the camera to views, take screenshots.

const SHOT_DIR: String = ".tmp/shots/"
## Comparison images like in the look reference: the HUD stays away, the look reference shows none.
const UI_LAYER_NAME: StringName = &"Hud"
## Field of view for comparison screenshots: 48 like in the look reference, not 75 like in the game.
const COMPARE_FOV: float = 48.0
## Prefix of the optional argument `scene:<path>` among the user args.
const SCENE_PREFIX: String = "scene:"
const DEFAULT_SCENE: String = "res://src/world/world.tscn"
const NO_CAMERA_MSG: String = "cam_driver: keine Camera3D in der Szene"
var _frames: int = 0
var _views: Array = []
var _scene_path: String = DEFAULT_SCENE


## Reads the scene path and views from the user args and loads the scene.
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	# Format je Ansicht: name:yaw:pitch:distance:tx:ty:tz
	for arg: String in args:
		if arg.begins_with(SCENE_PREFIX):
			_scene_path = arg.substr(SCENE_PREFIX.length())
		else:
			_views.append(arg.split(":"))
	change_scene_to_file(_scene_path)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		if _camera_or_report() == null:
			return true
		_hide_ui()
	var index: int = _frames / 60 - 1
	if _frames % 60 == 0 and index >= 0 and index < _views.size() + 1:
		if index > 0:
			var prev: PackedStringArray = _views[index - 1]
			root.get_texture().get_image().save_png(SHOT_DIR + prev[0] + ".png")
		if index < _views.size():
			var cam: Camera3D = _camera_or_report()
			if cam == null:
				return true
			_apply_view(cam, _views[index])
	return _frames > (_views.size() + 1) * 60


## Finds the camera in the current scene. If the scene or camera is missing, it's
## reported and null is returned.
func _camera_or_report() -> Camera3D:
	var cam: Camera3D = null
	if current_scene != null:
		cam = current_scene.find_child("Camera3D", true, false) as Camera3D
	if cam == null:
		push_error(NO_CAMERA_MSG)
	return cam


## Sets yaw, pitch, distance and target of the camera to a view.
func _apply_view(cam: Camera3D, v: PackedStringArray) -> void:
	cam.set("yaw", float(v[1]))
	cam.set("pitch", float(v[2]))
	cam.set("distance", float(v[3]))
	cam.set("target", Vector3(float(v[4]), float(v[5]), float(v[6])))
	cam.set("_idle", -1000.0)
	cam.set("fov", COMPARE_FOV)


## The HUD (hint text and FPS overlay) stays away in comparison images.
## The layer itself hides no children, so every CanvasItem is switched off individually.
func _hide_ui() -> void:
	var hud: CanvasLayer = current_scene.find_child(UI_LAYER_NAME, true, false) as CanvasLayer
	if hud == null:
		return
	for child: Node in hud.get_children():
		var item: CanvasItem = child as CanvasItem
		if item != null:
			item.visible = false
