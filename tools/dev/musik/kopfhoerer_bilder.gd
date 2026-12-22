extends SceneTree
## Pictures of the headphones on every monitor head, bare and with hats.
##   godot --path . --resolution 1600x900 --script tools/dev/start.gd -- \
##     res://tools/dev/musik/kopfhoerer_bilder.gd
## Images: user://radio_spiel/kopfhoerer_*.png.

const HATS: Array[String] = ["keine", "cap", "muetze", "filzhut", "zylinder", "katzenohren"]
const ROW := 5

var _stage := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("user://radio_spiel")
	root.add_child(_stage)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
	_stage.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.CITY_FOG
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.WINDOW_CREAM
	env.environment.ambient_light_energy = 0.7
	_stage.add_child(env)
	var cam := Camera3D.new()
	cam.fov = 32.0
	_stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.9, 7.6), Vector3(0.0, 1.15, 0.0))
	var heads: Array = V2Mapping.anker()["koepfe"].keys()
	await _row("koepfe_1", heads.slice(0, ROW), ["keine"])
	await _row("koepfe_2", heads.slice(ROW), ["keine"])
	for head: String in ["crt", "handy", "laptop"]:
		await _row("huete_" + head, [head], HATS)
	quit()


func _row(label: String, heads: Array, hats: Array) -> void:
	var figures: Array[Avatar] = []
	var count := heads.size() * hats.size()
	for i in count:
		var cfg := AvatarConfig.new()
		cfg.parts["kopf"] = heads[i / hats.size()]
		cfg.parts["frisur"] = "kurz"
		cfg.parts["kopfbedeckung"] = hats[i % hats.size()]
		var avatar := Avatar.new()
		_stage.add_child(avatar)
		avatar.position.x = (i - (count - 1) * 0.5) * 1.15
		avatar.rotation.y = 0.45
		avatar.apply(cfg)
		avatar.headphones.wear(true, false)
		figures.append(avatar)
	for i in 20:
		await process_frame
	root.get_texture().get_image().save_png("user://radio_spiel/kopfhoerer_%s.png" % label)
	print("Bild ", label, " ", heads, " ", hats)
	for avatar: Avatar in figures:
		avatar.queue_free()
	await process_frame
