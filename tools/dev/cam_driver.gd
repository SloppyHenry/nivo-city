extends SceneTree
## Kamera-Treiber: Welt laden, Kamera auf Ansichten setzen, Screenshots.

const SHOT_DIR: String = ".gyro_tmp/shots/"
## Vergleichsbilder wie im Mockup: das HUD bleibt weg, das Mockup zeigt keines.
const UI_LAYER_NAME: StringName = &"Hud"
## Sichtfeld für Vergleichs-Screenshots: 48 wie im Mockup, nicht 75 wie im Spiel.
const COMPARE_FOV: float = 48.0
## Präfix des optionalen Arguments `scene:<pfad>` unter den User-Args.
const SCENE_PREFIX: String = "scene:"
const DEFAULT_SCENE: String = "res://src/world/world.tscn"
const NO_CAMERA_MSG: String = "cam_driver: keine Camera3D in der Szene"
var _frames: int = 0
var _views: Array = []
var _scene_path: String = DEFAULT_SCENE


## Liest Szenenpfad und Ansichten aus den User-Args und lädt die Szene.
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


## Sucht die Kamera in der aktuellen Szene. Fehlt Szene oder Kamera, wird gemeldet und null geliefert.
func _camera_or_report() -> Camera3D:
	var cam: Camera3D = null
	if current_scene != null:
		cam = current_scene.find_child("Camera3D", true, false) as Camera3D
	if cam == null:
		push_error(NO_CAMERA_MSG)
	return cam


## Setzt Yaw, Pitch, Abstand und Ziel der Kamera auf eine Ansicht.
func _apply_view(cam: Camera3D, v: PackedStringArray) -> void:
	cam.set("yaw", float(v[1]))
	cam.set("pitch", float(v[2]))
	cam.set("distance", float(v[3]))
	cam.set("target", Vector3(float(v[4]), float(v[5]), float(v[6])))
	cam.set("_idle", -1000.0)
	cam.set("fov", COMPARE_FOV)


## Das HUD (Hinweistext und FPS-Overlay) bleibt in Vergleichsbildern weg.
## Der Layer selbst versteckt keine Kinder, also wird jedes CanvasItem einzeln ausgehen.
func _hide_ui() -> void:
	var hud: CanvasLayer = current_scene.find_child(UI_LAYER_NAME, true, false) as CanvasLayer
	if hud == null:
		return
	for child: Node in hud.get_children():
		var item: CanvasItem = child as CanvasItem
		if item != null:
			item.visible = false
