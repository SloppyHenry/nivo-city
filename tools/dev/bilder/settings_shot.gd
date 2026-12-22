extends SceneTree
## Shows what every graphics option changes: the same spots with only one option moved, traffic
## and people stopped. Prints the mean and the largest tile difference to the first picture of
## each case, and the noise between two pictures of the same state.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd -- \
##     res://tools/dev/bilder/settings_shot.gd faelle=glow,fog tag=vorher wetter=klar
## `sicht=strasse,hoch,weit` picks the spots, `warte=<s>` waits longer per picture (density),
## `vorschau` also writes the small pictures of the settings menu (one spot per option).
## Pictures: .tmp/shots/settings/<tag>_<case>_<view>_<value>.png. End: "SETTINGS SHOT fertig".

const DIR := "res://.tmp/shots/settings/"
## Case -> values of the option.
const CASES := {
	"glow": [0.0, 1.0, 2.0],
	"fog": [0.0, 0.4, 0.7, 1.0],
	"volumetric_fog": [false, true],
	"light_quality": [0, 1, 2, 3],
	"shadows": [0, 1, 2],
	"ssao": [false, true],
	"ssr": [false, true],
	"view_distance": [0, 1, 2],
	"citizen_density": [0.25, 1.0],
	"traffic_density": [0.25, 1.0],
	"fov": [60, 75, 100],
	"scanlines": [false, true],
	"render_height": [180, 270, 360, 540, 720],
	"preset": [0, 1, 2, 3],
	"brightness": [0.5, 1.0, 1.5],
	"contrast": [0.5, 1.0, 1.5],
	"saturation": [0.0, 1.0, 2.0],
}
const DISPLAY := ["brightness", "contrast", "saturation"]
const TILE := 40
const COMPARE := "res://src/ui/settings_menu/settings_compare.gd"
const PREVIEW_SIZE := Vector2i(480, 270)
## Effects of single pixels: the preview is a cut-out, not the whole picture made smaller.
const PIXEL_EXACT := ["scanlines", "render_height", "preset"]

var _tag := "jetzt"
var _names: Array = CASES.keys()
var _life: Node = null
var _cam: Camera3D = null
var _settle := 1.6
var _only: Array = []
var _preview := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("tag="):
			_tag = arg.trim_prefix("tag=")
		elif arg.begins_with("faelle="):
			_names = Array(arg.trim_prefix("faelle=").split(","))
		elif arg.begins_with("sicht="):
			_only = Array(arg.trim_prefix("sicht=").split(","))
		elif arg == "vorschau":
			_preview = true
		elif arg.begins_with("warte="):
			_settle = float(arg.trim_prefix("warte="))
		elif arg.begins_with("wetter="):
			Engine.set_meta(&"weather_forced", arg.trim_prefix("wetter="))
	DirAccess.make_dir_recursive_absolute(DIR)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	change_scene_to_file("res://src/world/world.tscn")
	await create_timer(1.0).timeout
	for i: int in 3000:
		await process_frame
		_life = root.find_child("CityLife", true, false)
		if _life != null and _life.call(&"pending_units") == 0:
			break
	await create_timer(8.0).timeout
	_hud_off()
	_cam = Camera3D.new()
	_life.get_parent().add_child(_cam)
	for name: String in _names:
		await _case(name)
	print("SETTINGS SHOT fertig")
	quit()


func _case(name: String) -> void:
	for view: Array in _views():
		var first: Image = null
		var values: Array = CASES[name]
		if _preview:
			values = load(COMPARE).LEVELS[StringName(name)]
		for value: Variant in values:
			_reset()
			_put(name, value)
			_aim(view)
			await create_timer(_settle).timeout
			_freeze(not name.ends_with("_density"))
			var img := await _shot()
			var path := "%s_%s_%s_%s.png" % [_tag, name, view[0], value]
			if _preview:
				_save_preview(img, name, values.find(value))
			img.save_png(DIR + path)
			if first == null:
				first = img
				await create_timer(0.6).timeout
				print("RAUSCHEN %s %s" % [path, _diff(img, await _shot())])
			else:
				print("UNTERSCHIED %s %s" % [path, _diff(first, img)])


## Small picture for the settings menu ([SettingsCompare]).
func _save_preview(img: Image, name: String, level: int) -> void:
	var small := img.duplicate() as Image
	if name in PIXEL_EXACT:
		small = img.get_region(Rect2i((img.get_size() - PREVIEW_SIZE) / 2, PREVIEW_SIZE))
	else:
		small.resize(PREVIEW_SIZE.x, PREVIEW_SIZE.y, Image.INTERPOLATE_LANCZOS)
	var path: String = load(COMPARE).path_of(name, level)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	small.convert(Image.FORMAT_RGB8)
	small.save_webp(path, true, 0.86)


func _shot() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## The normal state: preset high, everything else at its default.
func _reset() -> void:
	var data: Variant = root.get_node("Settings").data
	data.graphics.reset()
	data.display.brightness = 1.0
	data.display.contrast = 1.0
	data.display.saturation = 1.0


func _put(name: String, value: Variant) -> void:
	var settings := root.get_node("Settings")
	var graphics: RefCounted = settings.data.graphics
	if name == "preset":
		load("res://src/core/settings/graphics_presets.gd").apply(value, graphics)
	elif name in DISPLAY:
		settings.data.display.set(name, value)
	else:
		graphics.set(name, value)
	settings.changed.emit(&"display" if name in DISPLAY else &"graphics")


## Street level next to a lamp; down the same street from above; over its roofs.
func _views() -> Array:
	var pos: Array = _life.lamps.layout.positions
	var arms: Array = _life.lamps.layout.facings
	var i: int = pos.size() / 7
	var arm: Vector3 = arms[i]
	var along := Vector3(-arm.z, 0.0, arm.x).normalized()
	var eye: Vector3 = pos[i] + arm * 3.0 - along * 6.0 + Vector3.UP * 2.3
	var over: Vector3 = pos[i] + arm * 5.0 + Vector3.UP * 13.0
	var all := [
		["strasse", eye, eye + along * 30.0 + Vector3.UP * 3.5],
		["hoch", over, over + along * 45.0 - Vector3.UP * 10.0],
		["weit", over + Vector3.UP * 75.0, over + along * 300.0 + Vector3.UP * 25.0],
	]
	return all.filter(func(v: Array) -> bool: return _only.is_empty() or v[0] in _only)


func _aim(view: Array) -> void:
	_cam.position = view[1]
	_cam.look_at(view[2])
	_cam.make_current()
	var g: Variant = root.get_node("Settings").data.graphics
	_cam.fov = float(g.fov)
	_cam.far = load("res://src/world/environment/view_ranges.gd").camera_far(g.view_distance)


func _freeze(on: bool) -> void:
	for part: String in ["vehicles", "citizens"]:
		var node: Node = _life.get(part)
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if not on:
		var cars: int = _life.vehicles.vehicles.size()
		var at := Vector2(_cam.global_position.x, _cam.global_position.z)
		var near: Vector2i = _life.citizens.crowd.call(&"budget", at, 140.0)
		print("ANZAHL Autos %d, Leute im Umkreis %d" % [cars, near.y])


func _hud_off() -> void:
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false


## Mean difference and that of the strongest tile, both in % of full brightness.
func _diff(a: Image, b: Image) -> String:
	var sum := 0.0
	var count := 0
	var worst := 0.0
	for ty: int in range(0, a.get_height() - TILE + 1, TILE):
		for tx: int in range(0, a.get_width() - TILE + 1, TILE):
			var part := 0.0
			for y: int in range(ty, ty + TILE, 5):
				for x: int in range(tx, tx + TILE, 5):
					var c := a.get_pixel(x, y)
					var d := b.get_pixel(x, y)
					part += (absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b)) / 3.0
			part /= 64.0
			worst = maxf(worst, part)
			sum += part
			count += 1
	return "mittel=%.2f%% kachel=%.1f%%" % [100.0 * sum / count, 100.0 * worst]
