extends SceneTree
## B7: Bilder für die Abnahme im Bau-Modus (Fenster nötig). Untypisiert (--script).
##   godot --path . --script tools/dev/b7_shots.gd -- <far|bruecke|hang|karte>
## Bilder: .gyro_tmp/shots/b7_<name>.png

var _bm: Node = null
var _args := OS.get_cmdline_user_args()


func _initialize() -> void:
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	for i: int in 150:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	var roads: Object = _bm.get("roads")
	while not roads.store.is_ready():
		await process_frame
	await _frames(30)
	if "far" in _args:
		await _far()
	if "bruecke" in _args:
		await _bridge()
	if "hang" in _args:
		await _hang()
	if "karte" in _args:
		await _map_views()
	quit(0)


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(8)
	root.get_texture().get_image().save_png("res://.gyro_tmp/shots/b7_%s.png" % name)
	print("B7 BILD ", name)


func _jump(p: Vector2, h: float, wait: int = 40) -> void:
	_bm.get("cam").call("jump_to", p, h)
	await _frames(wait)


func _far() -> void:
	for h: float in [300.0, 400.0, 480.0, 600.0]:
		await _jump(Vector2(0.0, -100.0), h)
		await _shot("fern_%d" % int(h))


func _bridge() -> void:
	await _jump(Vector2(225.0, -470.0), 70.0)
	await _shot("bruecke_neontal")
	await _jump(Vector2(225.0, -470.0), 30.0)
	await _shot("bruecke_nah")


func _hang() -> void:
	for spot: Array in [[-700.0, 1000.0], [1200.0, 150.0], [900.0, 850.0]]:
		await _jump(Vector2(spot[0], spot[1]), 140.0, 160)
		await _shot("hang_%d_%d" % [int(spot[0]), int(spot[1])])


func _map_views() -> void:
	await _jump(_bm.get("map").get("bounds").get_center(), 900.0, 120)
	await _shot("karte_900")
	await _jump(Vector2(0.0, 0.0), 250.0, 60)
	await _shot("karte_kern")
