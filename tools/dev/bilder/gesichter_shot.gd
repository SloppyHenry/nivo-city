extends SceneTree
## Contact sheets of the monitor heads with atlas faces in .tmp/shots/. Needs a window.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/bilder/gesichter_shot.gd
## gesichter.png: nine heads (columns) with five expressions from the front and three oblique.
## gesichter_huete.png: avatars with hair and headwear. gesichter_passanten.png: pedestrians,
## the last two knocked out.

const SHOT_DIR := ".tmp/shots/"
const CELLS: Array[String] = ["neutral", "froh", "ueberrascht", "augen_zu", "sprechen_2"]
## Rows from the side: expression and yaw (rad).
const OBLIQUE: Array = [["neutral", 0.65], ["ueberrascht", -0.65], ["sprechen_2", 0.65]]
const STEP := Vector2(0.62, 0.78)
const HATS: Array[String] = [
	"keine", "cap", "keine", "hut", "keine", "krone", "keine", "bauhelm", "zylinder"
]
const HAIR: Array[String] = [
	"kurz", "lang", "afro", "bob", "iro", "lang", "dutt", "glatze", "zoepfe"
]
const WAIT := 12

var _frame := 0
var _sheet := 0
var _stage: Node3D
var _cam: Camera3D
## Own viewport, so the pictures do not depend on the window size.
var _view: SubViewport


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY.lightened(0.12)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.35
	env.environment.glow_enabled = true
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0.0)
	sun.light_energy = 0.8
	_view.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_view.add_child(_cam)
	_cam.make_current()
	_view.size = Vector2i(1500, 1680)
	_heads()


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < WAIT:
		return false
	_frame = 0
	var names := ["gesichter", "gesichter_huete", "gesichter_passanten"]
	_view.get_texture().get_image().save_png(SHOT_DIR + "%s.png" % names[_sheet])
	_sheet += 1
	if _sheet == names.size():
		return true
	_view.size = Vector2i(1800, 620)
	if _sheet == 1:
		_avatars()
	else:
		_pedestrians()
	return false


## Empty stage; the camera sees [param size] meters around [param center].
func _new_stage(center: Vector3, size: Vector2) -> void:
	if _stage != null:
		_stage.free()
	_stage = Node3D.new()
	_view.add_child(_stage)
	_cam.position = center + Vector3(0.0, 0.0, 4.0)
	_cam.size = size.y


func _heads() -> void:
	var rows := CELLS.size() + OBLIQUE.size()
	var extent := Vector2(V2Mapping.HEADS.size(), rows) * STEP
	_new_stage(Vector3(extent.x / 2.0 - 0.31, 0.6 - extent.y / 2.0, 0.0), extent)
	for x: int in V2Mapping.HEADS.size():
		for y: int in rows:
			var side: Array = [CELLS[y], 0.0] if y < CELLS.size() else OBLIQUE[y - CELLS.size()]
			var path := V2Mapping.head_glb(V2Mapping.HEADS[x])
			var head := (load(path) as PackedScene).instantiate() as Node3D
			_stage.add_child(head)
			head.position = Vector3(x * STEP.x, -y * STEP.y, 0.0)
			head.rotation.y = side[1]
			V2Materials.apply_head(head, {"gesicht": x, "gehaeuse": x})
			var meshes := head.find_children("*", "MeshInstance3D", true, false)
			MonitorFace.show_cell(meshes[0] as MeshInstance3D, side[0])


func _avatars() -> void:
	_new_stage(Vector3(4.0, 1.2, 0.0), Vector2(9.0, 3.1))
	for i: int in V2Mapping.HEADS.size():
		var cfg := AvatarConfig.new()
		cfg.parts["kopf"] = V2Mapping.HEADS[i]
		cfg.parts["frisur"] = HAIR[i]
		cfg.parts["kopfbedeckung"] = HATS[i]
		cfg.colors["gesicht"] = i
		cfg.expression = MonitorFace.CELLS[i]
		var fig := Avatar.new()
		_stage.add_child(fig)
		fig.position.x = float(i)
		fig.rotation.y = 0.3 if i % 2 == 0 else -0.3
		fig.apply(cfg)


func _pedestrians() -> void:
	_new_stage(Vector3(5.5, 1.2, 0.0), Vector2(12.0, 4.0))
	for i: int in 12:
		var p := CitizenProfile.new()
		p.skin_tone = NeonPalette.SKIN_TONES[i % NeonPalette.SKIN_TONES.size()]
		p.top_color = NeonPalette.CLOTHING[i % NeonPalette.CLOTHING.size()]
		p.bottom_color = NeonPalette.CLOTHING[(i * 3 + 1) % NeonPalette.CLOTHING.size()]
		p.hair_color = NeonPalette.HAIR_COLORS[i % NeonPalette.HAIR_COLORS.size()]
		p.hair_style = i % 5 as CitizenProfile.HairStyle
		var body := CitizenBody.new()
		_stage.add_child(body)
		body.position.x = float(i)
		body.setup(p)
		# Upright, so the picture shows the K.O. screen from the front.
		CitizenKo.show_on(body, 0.0, i >= 10)
