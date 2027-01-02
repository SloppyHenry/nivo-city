extends "res://tools/dev/licht/gehweg_licht_lauf.gd"
## Sequence for [code]relief_kosten.gd[/code].

const ROUNDS := 8
## Frames of one look in one round, and those left out after the change.
const COUNTED := 60
const SETTLE := 12
## Relief per look; the first one goes without the light in the shaders as well.
const LOOKS: Dictionary[String, Vector2] = {
	"ganz_ohne": Vector2.ZERO,
	"ohne": Vector2.ZERO,
	"neigung": Vector2(0.0, PavingRelief.RELIEF.y),
	"relief": PavingRelief.RELIEF,
}
## An alley of the old town: stand and look (x, z).
const ALLEY: Array[Vector2] = [Vector2(-312.0, 2.0), Vector2(-306.0, 9.0)]


func start(args: PackedStringArray = []) -> void:
	var g := Settings.data.graphics
	g.light_quality = SettingsOptions.Quality.HIGH
	g.volumetric_fog = true
	g.glow = 2.0
	g.fog = 0.3
	g.render_height = 720
	g.ssr = true
	g.ssao = true
	Settings.changed.emit(&"graphics")
	# A covered window is not drawn, its times would mean nothing.
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	await super(args)


func _views(xf: Transform3D, door: Vector3, lamp: Vector3) -> Dictionary:
	var out := super(xf, door, lamp)
	out.erase("front")
	var y := lamp.y
	out["gasse"] = [Vector3(ALLEY[0].x, y + 2.2, ALLEY[0].y), Vector3(ALLEY[1].x, y, ALLEY[1].y)]
	return out


func _compare(view: Array, label: String) -> void:
	_look(view)
	await _wait(3.0)
	for layer: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	await _rounds(label)
	# Without SSR and SSAO Godot needs no pass for the normals: does the way into the joints run twice?
	_screen_effects(false)
	await _rounds(label + "_ohne_ssr_ssao")
	_screen_effects(true)


func _screen_effects(on: bool) -> void:
	Settings.data.graphics.ssr = on
	Settings.data.graphics.ssao = on
	Settings.changed.emit(&"graphics")


func _rounds(label: String) -> void:
	var gpu: Dictionary[String, Array] = {}
	for turn: int in ROUNDS:
		for look: String in LOOKS:
			StreetLight.use(look != "ganz_ohne", get_tree())
			PavingRelief.use(LOOKS[look])
			gpu.get_or_add(look, []).append(await _gpu())
	StreetLight.use(true, get_tree())
	for look: String in LOOKS:
		var more: Array[float] = []
		for turn: int in ROUNDS:
			more.append(gpu[look][turn] - gpu["ohne"][turn])
		more.sort()
		var half := ROUNDS / 2
		print(
			(
				"GEHWEG MITTEL %s %s: GPU %.2f ms, gegen ohne Relief %+.2f (Runden %+.2f bis %+.2f)"
				% [
					label,
					look,
					_middle(gpu[look]),
					(more[half - 1] + more[half]) * 0.5,
					more[0],
					more[-1],
				]
			)
		)


func _gpu() -> float:
	var port := _cam.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	for i: int in SETTLE:
		await RenderingServer.frame_post_draw
	var drawn := Engine.get_frames_drawn()
	var sum := 0.0
	for i: int in COUNTED:
		await RenderingServer.frame_post_draw
		sum += RenderingServer.viewport_get_measured_render_time_gpu(port)
	if Engine.get_frames_drawn() - drawn < COUNTED or not DisplayServer.window_can_draw():
		print("GEHWEG: Fenster nicht gezeichnet, ungültig")
	return sum / COUNTED


func _middle(values: Array) -> float:
	var row := values.duplicate()
	row.sort()
	return (row[row.size() / 2 - 1] + row[row.size() / 2]) * 0.5
