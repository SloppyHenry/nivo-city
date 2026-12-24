extends Node
## Pictures of the printed street furniture (`.tmp/shots/street_<n>.png`): display side, back
## side, and a row of advertising columns and stops with their motifs.

const OUT := "res://.tmp/shots/street_%d.png"
const ROW: Array[String] = [
	"litfasssaeule",
	"bushaltestelle",
	"briefkasten",
	"muelleimer_stadt",
	"stromkasten",
	"parkscheinautomat",
	"infotafel_park",
]
const GAPS: Array[float] = [0.0, 3.2, 2.6, 1.0, 1.2, 1.2, 1.4]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	get_window().size = Vector2i(1920, 900)
	_light()
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.make_current()
	var x := 0.0
	for i: int in ROW.size():
		x += GAPS[i]
		_place(ROW[i], Vector3(x, 0.0, 0.0), PI)
		_place(ROW[i], Vector3(x, 0.0, -40.0), 0.0)
	for i: int in 6:
		_place(ROW[i % 2], Vector3(i * 3.4 - 3.0, 0.0, -80.0), PI)
	for shot: int in 3:
		cam.position = Vector3(5.3 if shot < 2 else 5.5, 1.5, 9.2 - shot * 40.0)
		for f: int in 20:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT % shot)
	get_tree().quit()


func _place(model: String, at: Vector3, turn: float) -> void:
	var key := "props/%s_neon" % model
	var where: Array[Transform3D] = [Transform3D(Basis(Vector3.UP, turn), at)]
	var body := MeshInstance3D.new()
	body.mesh = StreetFurniture._mesh(key)
	body.transform = where[0]
	add_child(body)
	add_child(StreetPrints.batch(model, key, where))


func _light() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.MOON
	env.environment.ambient_light_energy = 0.4
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	add_child(env)
	for row: int in 3:
		for x: float in [1.0, 5.5, 10.0]:
			var lamp := OmniLight3D.new()
			lamp.light_color = NeonPalette.LAMP_WARM
			lamp.light_energy = 2.0
			lamp.omni_range = 9.0
			lamp.position = Vector3(x, 3.6, 3.0 - row * 40.0)
			add_child(lamp)
