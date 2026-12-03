extends SceneTree
## Profil der Draw Calls je Kategorie: blendet Gruppen nacheinander aus und misst sichtbare und
## Schatten-Draw-Calls des 3D-Viewports. Braucht ein Fenster.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/messung/perf_profile.gd -- [name:yaw:pitch:dist:tx:ty:tz] [shot:<name>] [dump]
## Ohne Pose: Fahr-Ansicht (Standardkamera). Der Baum wird nach dem Start eingefroren.

const WARM := 300
const PER_STEP := 6
const SHOT_DIR := ".gyro_tmp/shots/"

var _frames := 0
var _pose: PackedStringArray = []
var _shot := ""
var _dump := false
var _sv: SubViewport
var _scene: Node3D
var _steps: Array = []
var _at := -1
var _wait := 0
var _base := Vector2i.ZERO


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shot:"):
			_shot = arg.trim_prefix("shot:")
		elif arg == "dump":
			_dump = true
		elif arg.contains(":"):
			_pose = arg.split(":")
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		_place_camera()
	if _frames < WARM:
		return false
	if _frames == WARM:
		paused = true
		_collect()
		_wait = PER_STEP
		return false
	_wait -= 1
	if _wait > 0:
		return false
	_wait = PER_STEP
	return _step()


func _place_camera() -> void:
	_scene = current_scene.find_child("Scene3D", true, false) as Node3D
	_sv = _scene.get_parent() as SubViewport
	if _pose.size() != 7:
		return
	var cam: Camera3D = _scene.get_node("Camera3D") as Camera3D
	cam.set("yaw", float(_pose[1]))
	cam.set("pitch", float(_pose[2]))
	cam.set("distance", float(_pose[3]))
	cam.set("target", Vector3(float(_pose[4]), float(_pose[5]), float(_pose[6])))
	cam.set("_idle", -1000.0)
	cam.call("apply_settings")


## Kategorie -> Liste der Knoten.
func _collect() -> void:
	var groups := {}
	for child: Node in _scene.get_node("Buildings").get_children():
		_add(groups, "Geb. " + _building_kind(child), child)
	for child: Node in _scene.get_node("Streets").get_children():
		var label := String(child.name)
		var kind := "Markierungen" if label.begins_with("Markierung") else "Straßen/Boden"
		_add(groups, kind, child)
	for child: Node in _scene.get_node("CityLife").get_children():
		if child.name == &"NeonSigns":
			for part: Node in child.get_children():
				var text := "Schilder Text" if part is Label3D else "Schilder Körper/Bänder"
				_add(groups, text, part)
		elif child is Node3D:
			_add(groups, String(child.name), child)
	if _dump:
		for k: String in groups:
			var names: Array = (groups[k] as Array).slice(0, 6).map(
				func(n: Node) -> String: return String(n.name)
			)
			print("DUMP %s (%d): %s" % [k, (groups[k] as Array).size(), names])
	_steps = [["alles", []]]
	for k: String in groups:
		_steps.append([k, groups[k]])


static func _add(groups: Dictionary, key: String, node: Node) -> void:
	if not groups.has(key):
		groups[key] = []
	(groups[key] as Array).append(node)


static func _building_kind(node: Node) -> String:
	var label := String(node.name)
	if not node is MultiMeshInstance3D:
		return "Inseln/Zaun/Boden"
	var group := label.get_slice("_", 0)
	var far := "fern" if label.ends_with("_fern") else "nah"
	if group in ["baeume", "pflanzen", "strasse", "deko", "park", "natur", "garten"]:
		return "Grün/Props (%s) %s" % [group, far]
	return "Häuser %s" % far


func _info(type: int) -> int:
	return int(
		RenderingServer.viewport_get_render_info(
			_sv.get_viewport_rid(), type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	)


func _measure() -> Vector2i:
	return Vector2i(
		_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE),
		_info(RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW)
	)


func _step() -> bool:
	if _at >= 0:
		# Auch ohne sichtbares Fenster zeichnen, sonst bleiben die Zähler stehen.
		RenderingServer.force_draw()
		RenderingServer.force_draw()
		var now := _measure()
		if _at == 0:
			_base = now
			print("PROFIL alles sichtbar=%d schatten=%d" % [now.x, now.y])
			if not _shot.is_empty():
				root.get_texture().get_image().save_png(SHOT_DIR + _shot + ".png")
		else:
			var d := _base - now
			print("PROFIL %s|%d|%d" % [_steps[_at][0], d.x, d.y])
		_show(_at, true)
	_at += 1
	if _at >= _steps.size():
		return true
	_show(_at, false)
	return false


func _show(i: int, on: bool) -> void:
	for n: Node in _steps[i][1]:
		var n3 := n as Node3D
		if n3 == null:
			continue
		if on:
			n3.visible = n3.get_meta(&"was", true)
		else:
			n3.set_meta(&"was", n3.visible)
			n3.visible = false
