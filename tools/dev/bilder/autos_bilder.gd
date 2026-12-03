extends SceneTree
## Autos im Sichtfeld: Bildserie aus drei Lagen und Zählung, wie viele davon gezeichnet werden.
## Braucht ein Fenster.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/bilder/autos_bilder.gd -- vorher|nachher
## Ergebnis: `.gyro_tmp/shots/autos_<name>_<lage>.png` und Zeilen "AUTOS …".

const WARM := 420
## Lage -> [Kamera, Ziel].
const POSES := {
	"aussen": [Vector3(520.0, 120.0, 520.0), Vector3(250.0, 0.0, 250.0)],
	"allee": [Vector3(-60.0, 60.0, 470.0), Vector3(-60.0, 0.0, 100.0)],
	"oben": [Vector3(0.0, 420.0, 330.0), Vector3(0.0, 0.0, 0.0)],
}

var _frames := 0
var _at := 0
var _cam := Camera3D.new()
var _name := "nachher"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_name = args[0]
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		var scene := current_scene.find_child("Scene3D", true, false) as Node3D
		_cam.far = 4000.0
		scene.add_child(_cam)
		_aim()
	if _frames < WARM:
		return false
	var key: String = POSES.keys()[_at]
	_report(key)
	root.get_texture().get_image().save_png(".gyro_tmp/shots/autos_%s_%s.png" % [_name, key])
	_at += 1
	if _at >= POSES.size():
		return true
	_aim()
	_frames = WARM - 90
	return false


func _aim() -> void:
	var pose: Array = POSES.values()[_at]
	_cam.look_at_from_position(pose[0], pose[1])
	_cam.make_current()


## Autos im Sichtfeld und davon gezeichnete (sichtbar und innerhalb der Sichtweite).
func _report(key: String) -> void:
	var life := current_scene.find_child("CityLife", true, false)
	var inside := 0
	var drawn := 0
	for car: Node3D in life.get("vehicles").get("vehicles"):
		var at := car.global_position
		if not _cam.is_position_in_frustum(at):
			continue
		inside += 1
		var body := car.get("body") as GeometryInstance3D
		var reach := body.visibility_range_end
		drawn += int(car.visible and _cam.global_position.distance_to(at) < reach)
	var info := RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	var calls := RenderingServer.get_rendering_info(info)
	print("AUTOS %s %s im_bild=%d gezeichnet=%d draw_calls=%d" % [_name, key, inside, drawn, calls])
