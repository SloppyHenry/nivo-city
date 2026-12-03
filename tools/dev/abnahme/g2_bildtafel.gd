extends SceneTree
## G2.10 Bildtafel: 36 Kombinationen aus der Passprüfung als Raster (6 × 6), Ganzkörper.
##   godot --path . --audio-driver Dummy --resolution 1280x800 --script tools/dev/abnahme/g2_bildtafel.gd
## Mit `-- clips` stattdessen: Clips auf allen Größen (Füße am Boden, verdrehte Glieder).
## Bilder: docs/pruefung/G2_10_bildtafel.png bzw. G2_10_clips.png

const PassCheck := preload("res://tools/dev/abnahme/g2_stichprobe.gd")
const CELL := Vector2i(240, 320)
const COLS := 6
const COUNT := 36
const CLIPS: Array[String] = ["gehen", "rennen", "sitzen", "winken", "springen", "haende_hoch"]

var _view: SubViewport
var _figure: Avatar
var _label: Label


func _initialize() -> void:
	_view = SubViewport.new()
	_view.size = CELL
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.own_world_3d = true
	root.add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.AMBIENT
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = NeonPalette.MOON
	env.environment.ambient_light_energy = 0.6
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	_view.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.05, 3.4)
	cam.fov = 40.0
	_view.add_child(cam)
	_figure = Avatar.new()
	_figure.rotation_degrees.y = 20.0
	_view.add_child(_figure)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 11)
	_label.position = Vector2(4, 2)
	_view.add_child(_label)
	_run.call_deferred()


func _run() -> void:
	var clips: bool = "clips" in OS.get_cmdline_user_args()
	var cells: Array[Image] = []
	var extra: Array = Array(OS.get_cmdline_user_args()).slice(1)
	var chair: bool = extra.has("rollstuhl")
	extra.erase("rollstuhl")
	var list: Array = extra if not extra.is_empty() else CLIPS
	if clips:
		for h: float in [0.85, 1.0, 1.15]:
			for clip: String in list:
				var c := {"groesse": str(h)}
				if chair:
					c["acc"] = "rollstuhl"
				cells.append(await _shot(c, clip))
	else:
		var combos: Array[Dictionary] = PassCheck.pairwise()
		for i: int in COUNT:
			cells.append(await _shot(combos[i * combos.size() / COUNT], ""))
	var out := "res://docs/pruefung/G2_10_%s.png" % ("clips" if clips else "bildtafel")
	_sheet(cells).save_png(out)
	print("Bildtafel: ", out)
	quit()


func _shot(c: Dictionary, clip: String) -> Image:
	var cfg: AvatarConfig = PassCheck.config_of(c)
	if c.has("acc"):
		cfg.parts.erase("acc")
		cfg.accessories.assign([c["acc"]])
	cfg.colors["oberteil"] = absi(c.hash()) % 7 + 2
	cfg.colors["jacke"] = absi(c.hash() / 7) % 7 + 2
	_figure.apply(cfg)
	_figure.player.play(clip if clip != "" else "stehen")
	_figure.player.seek(0.4 if clip != "" else 0.0, true)
	_figure.player.pause()
	var text: PackedStringArray = []
	for k: String in [
		"kopf", "frisur", "kopfbedeckung", "oberteil", "jacke", "hose", "schuhe", "groesse"
	]:
		if c.has(k):
			text.append(str(c[k]))
	if clip != "":
		text.append(clip)
	_label.text = "\n".join(text)
	for i: int in 4:
		await process_frame
	return _view.get_texture().get_image()


static func _sheet(cells: Array[Image]) -> Image:
	var rows: int = ceili(cells.size() / float(COLS))
	var img := Image.create(CELL.x * COLS, CELL.y * rows, false, Image.FORMAT_RGBA8)
	for i: int in cells.size():
		var cell: Image = cells[i]
		cell.convert(Image.FORMAT_RGBA8)
		img.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % COLS, i / COLS) * CELL)
	return img
