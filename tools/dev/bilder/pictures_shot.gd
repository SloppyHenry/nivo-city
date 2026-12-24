extends Node
## Pictures in frames (`.tmp/shots/pictures_*.png`): all eight frames on a wall with their own
## and with chosen motifs, and the picture choice of the furnishing editor.

const OUT := "res://.tmp/shots/pictures_%s.png"
const KEY := "innen/wohnen/einzimmer"
const ROWS: Array = [
	[["wandbild_billig", 0.6], ["wandbild_solide", 1.9], ["wandbild_luxus", 3.7]],
	[["bild_poster_schrott", 0.5], ["gemaelde_landschaft", 1.65], ["bild_poster_neon", 2.85]],
	[["gemaelde_abstrakt", 0.8], ["gemaelde_luxus_triptychon", 2.75]],
]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	get_window().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.MOON
	env.environment.ambient_light_energy = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	add_child(env)
	await _wall("own", -1)
	await _wall("chosen", 5)
	await _editor()
	get_tree().quit()


func _wall(title: String, pick: int) -> void:
	var root := Node3D.new()
	add_child(root)
	var back := MeshInstance3D.new()
	back.mesh = BoxMesh.new()
	(back.mesh as BoxMesh).size = Vector3(6.0, 4.6, 0.1)
	back.position = Vector3(2.3, 2.0, -0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.BUILDING_BASE[1]
	back.material_override = mat
	root.add_child(back)
	for r: int in ROWS.size():
		for e: Array in ROWS[r]:
			var node := HomeFurnishing.instantiate_piece(e[0])
			node.position = Vector3(e[1], 2.75 - r * 1.3, 0.0)
			node.rotation.y = PI
			root.add_child(node)
			if pick >= 0:
				var list := HomePictures.choices(e[0])
				HomePictures.hang(node, str(list[(pick + r * 3) % list.size()]["id"]))
	var lamp := OmniLight3D.new()
	lamp.light_color = NeonPalette.LAMP_WARM
	lamp.light_energy = 2.2
	lamp.omni_range = 8.0
	lamp.position = Vector3(2.3, 3.4, 2.4)
	root.add_child(lamp)
	var cam := Camera3D.new()
	cam.position = Vector3(2.3, 2.0, 5.0)
	cam.fov = 48.0
	root.add_child(cam)
	cam.make_current()
	await _snap(title)
	root.queue_free()


func _editor() -> void:
	var stand := HomeRules.view({}, "lokal", KEY)
	var hung := {
		"uid": "m90",
		"teil": "wandbild_solide",
		"x": -3.41,
		"y": 1.9,
		"z": 0.7,
		"rot": 3,
		"farbe": "standard",
		"wand": "-x",
		"auf": "",
		"motiv": "koi",
	}
	(stand["moebel"] as Array).append(hung)
	var cat := InteriorCatalog.load_file()
	var scene := load("res://assets/models/%s.glb" % KEY) as PackedScene
	var model := InteriorModel.from_scene(KEY, scene, cat.entry(KEY))
	var room := InteriorRoom.new()
	add_child(room)
	room.show_floor(model, model.floor_data(0, true))
	HomeFurnishing.new().apply(room, stand)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0.6, 1.6, 0.2)
	cam.look_at(Vector3(-3.4, 1.5, 1.7), Vector3.UP)
	cam.make_current()
	await _snap("room")
	var hud := CanvasLayer.new()
	add_child(hud)
	var editor := HomeEditor.new()
	add_child(editor)
	editor.open(room, null, hud, stand, 2450)
	editor.set_tool(&"select")
	editor.ctx.select_one("m90")
	await _snap("editor")


func _snap(title: String) -> void:
	for i: int in 40:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(OUT % title)
