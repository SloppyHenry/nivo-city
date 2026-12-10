extends SceneTree
## Images of newly imported building GLBs (the game's flattened near mesh), placed one at a time next to the
## player in the running city, plus triangle count and draw calls per model.
## Needs a window.
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/bilder/restliche_assets_shot.gd
## Result: `.tmp/shots/asset_<group>_<name>.png` and "ASSET …" lines.

const WARM := 600
const KEYS := [
	"koeln_kirchen/koelner_dom",
	"koeln_kirchen/gross_st_martin",
	"koeln_wahrzeichen/kranhaus_mitte",
	"koeln_wahrzeichen/hahnentorburg",
	"bonn_wahrzeichen_p2/",
	"bonn_wahrzeichen2/",
	"chinatown/pagodenhaus",
	"little_italy/pizzeria",
	"villen/villa_artdeco",
	"hafen/hafenkran",
	"weltwahrzeichen/sternentor",
	"haeuser/reihenhaus3_1",
]

var _frames := 0
var _cam := Camera3D.new()
var _queue: Array = []
var _wait := 0
var _node: Node3D
var _key := ""
var _anchor := Vector3.ZERO


func _initialize() -> void:
	change_scene_to_file("res://src/world/world.tscn")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < WARM:
		return false
	if _frames == WARM:
		var scene := current_scene.find_child("Scene3D", true, false) as Node3D
		scene.add_child(_cam)
		_cam.make_current()
		var player := current_scene.find_child("Player", true, false) as Node3D
		if player != null:
			_anchor = player.global_position
		for k: String in KEYS:
			_queue.append(k if not k.ends_with("/") else _first_in(k.trim_suffix("/")))
		DirAccess.make_dir_recursive_absolute(".tmp/shots")
		return false
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			_shoot()
		return false
	if _queue.is_empty():
		return true
	_place(str(_queue.pop_front()))
	_wait = 30
	return false


func _first_in(group: String) -> String:
	for f: String in DirAccess.get_files_at("res://assets/models/" + group):
		if f.ends_with(".glb"):
			return group + "/" + f.get_basename()
	return ""


func _place(key: String) -> void:
	_key = key
	var assets: Variant = load("res://src/world/assets/building_assets.gd")
	var mesh: Variant = assets.near_mesh(key)
	if mesh == null:
		print("ASSET %s missing" % key)
		return
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	_node = Node3D.new()
	_node.add_child(mi)
	current_scene.find_child("Scene3D", true, false).add_child(_node)
	var spot := _anchor + Vector3(0, 0, -60)
	_node.global_position = spot
	var aabb := _aabb(_node)
	var size := maxf(aabb.size.length(), 4.0)
	var center := spot + aabb.get_center()
	_cam.far = size * 10.0
	_cam.look_at_from_position(center + Vector3(0.7, 0.45, 1.0).normalized() * size, center)


func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := (
			(n as Node3D).global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		)
		out = b if first else out.merge(b)
		first = false
	return out


func _shoot() -> void:
	if _node == null:
		return
	var tris := 0
	for c: Node in _node.find_children("*", "MeshInstance3D", true, false):
		var mesh := (c as MeshInstance3D).mesh
		for s: int in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	var dc := RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	print(
		(
			"ASSET %s tris=%d draw_calls_frame=%d fps=%d"
			% [_key, tris, dc, Engine.get_frames_per_second()]
		)
	)
	root.get_texture().get_image().save_png(".tmp/shots/asset_%s.png" % _key.replace("/", "_"))
	_node.queue_free()
	_node = null
