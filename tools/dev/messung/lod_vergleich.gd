extends SceneTree
## Near vs. far mesh per building model in the same camera: overlap of the outlines (IoU),
## mean brightness and share of glowing pixels. Needs a window.
##   godot --path . --audio-driver Dummy --script tools/dev/messung/lod_vergleich.gd -- [bild] [model…]
## Output "LOD modell|iou|hell nah|hell fern|licht nah|licht fern|Farbabstand"; "bild" saves
## `.tmp/shots/lod_modell_<name>.png` (near on the left, far on the right).

const SIZE := 256
const BACK := Color(1.0, 0.0, 1.0)
## Pixels brighter than this count as glowing.
const LIT := 0.45
## Below this the outline of the far level counts as wrong; near mesh only up to this many triangles.
const GOOD_IOU := 0.82
const STEP := 0.6
const NEAR_TRIANGLES := 12000

var _views: Array[SubViewport] = []
var _meshes: Array[MeshInstance3D] = []
var _cams: Array[Camera3D] = []
var _keys: PackedStringArray = []
var _shots := false
var _at := -1
var _wait := 0
var _bad: Array = []
var _write := "schreib" in OS.get_cmdline_user_args()
var _table := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_shots = "bild" in args
	_wait = 20
	for a: String in args:
		if a.contains("/"):
			_keys.append(a)
	if _keys.is_empty():
		_keys = _all_keys()
	if _write:
		for k: String in _keys:
			_table[k] = FarMatch.entry(k).duplicate()
	for i: int in 2:
		_add_view()


static func _all_keys() -> PackedStringArray:
	var out: PackedStringArray = []
	var skip := [
		"baeume",
		"buesche",
		"gras",
		"blumen",
		"strasse",
		"dachbausatz",
		"menschen",
		"nivopixelv2",
		"pommesbude",
		"strassenkehren",
	]
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		if dir in skip:
			continue
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			if f.ends_with(".glb"):
				out.append(dir + "/" + f.trim_suffix(".glb"))
	return out


func _add_view() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.AMBIENT
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.light_energy = 0.6
	view.add_child(sun)
	var mesh := MeshInstance3D.new()
	view.add_child(mesh)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.add_child(cam)
	cam.current = true
	_views.append(view)
	_meshes.append(mesh)
	_cams.append(cam)


func _show(key: String) -> void:
	var near := BuildingAssets.near_mesh(key)
	var box := near.get_aabb().merge(BuildingAssets.far_mesh(key).get_aabb())
	_meshes[0].mesh = near
	_meshes[1].mesh = BuildingAssets.far_mesh(key)
	var mid := box.get_center()
	var span := maxf(box.size.length(), 1.0)
	for cam: Camera3D in _cams:
		cam.size = span
		cam.far = span * 6.0
		cam.look_at_from_position(mid + Vector3(1.0, 0.55, 1.3).normalized() * span * 2.0, mid)


func _process(_delta: float) -> bool:
	if _at < 0:
		DisplayServer.window_move_to_foreground()
	if _wait > 0:
		_wait -= 1
		return false
	if _at >= 0:
		_compare(_keys[_at])
	_at += 1
	if _at >= _keys.size():
		_bad.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var sum := 0.0
		for e: Array in _bad:
			sum += e[0]
		print("LOD Mittel IoU %.3f über %d Modelle" % [sum / _bad.size(), _bad.size()])
		for e: Array in _bad.slice(0, 15):
			print("LOD schlecht %.3f %s" % [e[0], e[1]])
		if _write:
			var file := FileAccess.open(FarMatch.TABLE, FileAccess.WRITE)
			file.store_string(JSON.stringify(_table, "\t"))
		return true
	_show(_keys[_at])
	_wait = 8
	return false


func _compare(key: String) -> void:
	# Draw even when the window is covered, otherwise old images are compared.
	RenderingServer.force_draw()
	var a := _views[0].get_texture().get_image()
	var b := _views[1].get_texture().get_image()
	var both := 0
	var any := 0
	var stats := [Vector3.ZERO, Vector3.ZERO]
	var colors := [Vector3.ZERO, Vector3.ZERO]
	for y: int in range(0, SIZE, 2):
		for x: int in range(0, SIZE, 2):
			var px := [a.get_pixel(x, y), b.get_pixel(x, y)]
			var solid := [not _is_back(px[0]), not _is_back(px[1])]
			any += int(solid[0] or solid[1])
			both += int(solid[0] and solid[1])
			for i: int in 2:
				if solid[i]:
					var l: float = (px[i] as Color).get_luminance()
					stats[i] += Vector3(1.0, l, float(l > LIT))
					var c: Color = (px[i] as Color).srgb_to_linear()
					colors[i] += Vector3(c.r, c.g, c.b)
	var iou := float(both) / maxi(any, 1)
	var n: Vector3 = stats[0] / maxf((stats[0] as Vector3).x, 1.0)
	var f: Vector3 = stats[1] / maxf((stats[1] as Vector3).x, 1.0)
	var gap: float = (colors[0] / maxf((stats[0] as Vector3).x, 1.0)).distance_to(
		colors[1] / maxf((stats[1] as Vector3).x, 1.0)
	)
	print("LOD %s|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f" % [key, iou, n.y, f.y, n.z, f.z, gap])
	_bad.append([iou, key])
	if _write:
		var mean: Array[Vector3] = []
		for i: int in 2:
			var area := maxf((stats[i] as Vector3).x, 1.0)
			mean.append((colors[i] / area).max(Vector3.ONE * 0.002))
		_note(key, iou, mean[0] / mean[1])
	if _shots:
		var pair := Image.create(SIZE * 2 + 4, SIZE, false, a.get_format())
		pair.blit_rect(a, Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
		pair.blit_rect(b, Rect2i(0, 0, SIZE, SIZE), Vector2i(SIZE + 4, 0))
		pair.save_png(".tmp/shots/lod_modell_%s.png" % key.replace("/", "_"))


## Update the table: bad outline → near mesh, otherwise adjust factors.
func _note(key: String, iou: float, ratio: Vector3) -> void:
	var e: Dictionary = _table[key]
	if e.get("nah", false):
		return
	var near := BuildingAssets.near_mesh(key)
	var small := near.get_faces().size() / 3 <= NEAR_TRIANGLES
	if iou < GOOD_IOU and small and near.get_surface_count() <= FarMatch.NEAR_SURFACES:
		_table[key] = {"nah": true}
		return
	# Adjust with damping so it settles over several runs.
	var old: Array = e.get("hell", [1.0, 1.0, 1.0])
	var damp := Vector3(pow(ratio.x, STEP), pow(ratio.y, STEP), pow(ratio.z, STEP))
	var gain := (Vector3(old[0], old[1], old[2]) * damp).clamp(Vector3.ONE * 0.4, Vector3.ONE * 3.5)
	e["hell"] = [snappedf(gain.x, 0.01), snappedf(gain.y, 0.01), snappedf(gain.z, 0.01)]


static func _is_back(c: Color) -> bool:
	return c.r > 0.9 and c.b > 0.9 and c.g < 0.1
