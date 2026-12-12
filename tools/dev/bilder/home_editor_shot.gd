extends Node
## Captures two real screenshots of the starter Spilunke and the Sims-style furnishing editor
## into `.tmp/shots/spilunke_innen.png` and `.tmp/shots/einrichtungsmodus.png`.

const OUT_DIR := "res://.tmp/shots"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	get_window().size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.NIGHT_SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.AMBIENT
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var cat := InteriorCatalog.load_file()
	var key := "innen/wohnen/einzimmer"
	var scene := load("res://assets/models/%s.glb" % key) as PackedScene
	var model := InteriorModel.from_scene(key, scene, cat.entry(key))
	var room := InteriorRoom.new()
	add_child(room)
	room.show_floor(model, model.floor_data(0, true))
	var stand := HomeRules.view({}, "lokal", key)
	var furn := HomeFurnishing.new()
	furn.apply(room, stand)
	# Shot 1: Inside the ranzige Start-Spilunke (eye-level from entrance)
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(-1.4, 1.55, -2.8)
	cam.look_at(Vector3(0.6, 0.9, 1.2), Vector3.UP)
	cam.make_current()
	await _snap("spilunke_innen.png")
	# Shot 2: Sims-style Einrichtungsmodus (ceiling hidden, grid, gizmo, ghost, UI)
	room.set_ceiling_visible(false)
	var ecam := HomeEditorCamera.new()
	room.add_child(ecam)
	ecam.setup(room, Vector2(5.0, 7.0))
	ecam.yaw = 42.0
	ecam.dist = 8.2
	ecam._apply()
	ecam.make_current()
	var vis := HomeEditorVisuals.new()
	room.add_child(vis)
	vis.configure_grid(Vector2(5.0, 7.0), HomeEditorSnap.FLOOR_Y)
	vis.show_ghost("wandbild_solide", Vector3(2.44, 1.35, -0.4), 3, true, true)
	var hud := CanvasLayer.new()
	add_child(hud)
	var ui := HomeEditorUi.new()
	hud.add_child(ui)
	ui.set_status(2450, "Einzimmer", (stand.get("moebel", []) as Array).size())
	ui.set_selection(true, "cyan")
	await _snap("einrichtungsmodus.png")
	get_tree().quit()


func _snap(file_name: String) -> void:
	for _i: int in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT_DIR.path_join(file_name))
	print("Saved: %s" % OUT_DIR.path_join(file_name))
