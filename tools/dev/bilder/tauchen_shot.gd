extends SceneTree
## Contact sheets of swimwear and diving gear on the player figure, in the game's own materials.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/bilder/tauchen_shot.gd
## Images: .tmp/shots/tauchen/ (kleidung, koepfe, haare, wasser). End: "TAUCHEN SHOT fertig".
## Dynamically typed: game classes only exist after the first frame.

const DIR := "res://.tmp/shots/tauchen/"
const GEAR := ["tauchermaske", "tauchflasche", "flossen", "tauchlampe"]
const SNORKEL := ["tauchermaske", "schnorchel", "flossen", "unterwasser_scooter"]
const HAIR := ["kurz", "seitenscheitel", "bob", "lang", "locken", "afro", "locs", "dutt", "iro"]

var _box: SubViewport
var _cam := Camera3D.new()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_box = SubViewport.new()
	_box.own_world_3d = true
	_box.size = Vector2i(1800, 760)
	_box.msaa_3d = Viewport.MSAA_4X
	_box.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_box)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.52, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	_box.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	_box.add_child(sun)
	_cam.fov = 20.0
	_box.add_child(_cam)
	_run()


func _run() -> void:
	await process_frame
	var mapping: Variant = load("res://src/avatar/v2/v2_mapping.gd")
	var heads: Array = mapping.HEADS
	var swim: Array = (mapping.OUTFITS as Array).slice(-12)
	await _row("kleidung", swim, func(id: String) -> Dictionary: return {"outfit": id})
	var dive := func(h: String) -> Dictionary:
		return {"kopf": h, "outfit": "neopren_kurz", "worn": GEAR}
	await _row("koepfe", heads, dive)
	var hair := func(h: String) -> Dictionary:
		return {"frisur": h, "outfit": "bikini_sport", "worn": SNORKEL}
	await _row("haare", HAIR, hair)
	var clips := ["Scooter_Dive", "Scooter_Surface", "Scooter_Idle", "Lamp_Dive", "Swim_Tread"]
	var water := func(c: String) -> Dictionary:
		var worn := GEAR if c in ["Lamp_Dive", "Swim_Tread"] else SNORKEL
		return {"clip": c, "outfit": "neopren_lang", "worn": worn}
	await _row("wasser", clips, water, 2.4)
	print("TAUCHEN SHOT fertig")
	quit()


func _row(label: String, ids: Array, look: Callable, gap := 1.15) -> void:
	var figures: Array[Node3D] = []
	for i: int in ids.size():
		var d: Dictionary = look.call(ids[i])
		var cfg: Variant = load("res://src/avatar/data/avatar_config.gd").new()
		cfg.parts["kopf"] = d.get("kopf", "crt")
		cfg.parts["frisur"] = d.get("frisur", "glatze")
		cfg.v2_outfit = d["outfit"]
		cfg.accessories.assign(d.get("worn", []))
		var a: Node3D = load("res://src/avatar/avatar.gd").new()
		a.dive.always = true
		_box.add_child(a)
		a.apply(cfg)
		a.position.x = (i - (ids.size() - 1) * 0.5) * gap
		a.rotation.y = 0.5
		if d.has("clip"):
			a.motion.swim(StringName(d["clip"]), 1.0, 0.0)
		figures.append(a)
	var wide := ids.size() * gap
	var dist := wide * 0.5 / (tan(deg_to_rad(10.0)) * 1800.0 / 760.0) + 1.0
	for side: Array in [["vorn", 1.0], ["hinten", -1.0]]:
		_cam.look_at_from_position(Vector3(0, 1.5, dist * side[1]), Vector3(0, 0.85, 0))
		for i: int in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		_box.get_texture().get_image().save_png(DIR + "%s_%s.png" % [label, side[0]])
	for a: Node3D in figures:
		a.queue_free()
	await process_frame
