extends SceneTree
## Figuren-Treiber: legt die Kamera auf eine Gruppe Bürger:innen und speichert
## Screenshots, um die Lesbarkeit der Figuren zu prüfen.

const SHOT_DIR: String = ".gyro_tmp/shots/"
## Vergleichsbilder wie im Mockup: das HUD bleibt weg, sonst verfälscht es die Mitte.
const UI_LAYER_NAME: StringName = &"Hud"
## Frame, ab dem die Kamera auf die Figuren gelegt wird.
const AIM_FRAME: int = 30
## Frames für den ersten und den letzten Screenshot (nach der Kamera-Dämpfung).
const FIRST_SHOT: int = 150
const LAST_SHOT: int = 260
## Frame, ab dem die Kamera auf eine Bürgerin mit Hund gelegt wird.
const DOG_AIM: int = 200
## Suchradius der Figuren um die Kartenmitte in m (neue Stadt: unbegrenzt, nächste gewinnt).
const SEARCH_RADIUS: float = 1.0e9
## Blickpunkt über dem Boden der Figuren.
const LOOK_Y: float = 0.9
## Kamera-Einstellung: yaw, pitch und Abstand in m.
const CAM_YAW: float = 0.6
const CAM_PITCH: float = 0.16
const CAM_DIST: float = 7.0

var _frames: int = 0


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


## Ein Frame: Figuren suchen, Kamera setzen, Screenshot.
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


## Legt die Kamera auf einen Blickpunkt; die Damping folgt später.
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


## Ziel der nächsten Figur zur Kartenmitte, etwas über dem Boden.
func _nearest_center(spawner: Node) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var best_dist: float = SEARCH_RADIUS
	for c: Node in spawner.citizens:
		var flat := Vector2(c.position.x, c.position.z)
		if flat.length() <= best_dist:
			best_dist = flat.length()
			best = c.position
	return Vector3(best.x, LOOK_Y, best.z)


## Ziel der nächsten Bürgerin mit Hund.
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


## Findet den CitizenSpawner in der Stadt.
func _spawner(scene: Node) -> Node:
	if scene == null:
		return null
	return scene.find_child("Citizens", true, false)


## Das HUD aus den Screenshots ausblenden; der Layer versteckt keine Kinder.
func _hide_ui() -> void:
	var hud: CanvasLayer = current_scene.find_child(UI_LAYER_NAME, true, false) as CanvasLayer
	if hud == null:
		return
	for child: Node in hud.get_children():
		var item: CanvasItem = child as CanvasItem
		if item != null:
			item.visible = false
