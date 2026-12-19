class_name HomePhoto
extends Node
## Photo mode of the furnishing editor: the surfaces (bars, panels, grid, selection marks) go
## away, the camera may go lower and closer, Enter or Space takes the picture and keeps it as
## the home's picture (`user://wohnungsbilder/<home>.png`), H or Esc leaves. The picture
## stays on this computer; the transfer to the phone is a card of its own.

const DIR := "user://wohnungsbilder"
const PITCH_LOW := 4.0
const DIST_LOW := 1.2

var active := false
var pill: Button
var last_path := ""
## Set by the editor while it is open ([HomeEditorProps]).
var ctx: HomeEditorCtx


func attach(row: HBoxContainer, before: int) -> void:
	pill = BuildDockLayout.pill(&"picture", "Foto", false, toggle)
	pill.name = "Foto"
	pill.tooltip_text = "Fotomodus (H): freie Kamera, Enter knipst, Esc zurück"
	row.add_child(pill)
	row.move_child(pill, before)


## File of the home picture for room model [param typ].
static func path_of(typ: String) -> String:
	return "%s/%s.png" % [DIR, typ.md5_text().left(12)]


## The saved home picture of [param typ], or null.
static func picture(typ: String) -> Texture2D:
	var path := path_of(typ)
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	return ImageTexture.create_from_image(img) if img != null else null


func toggle() -> void:
	if ctx == null or ctx.dock == null:
		return
	active = not active
	ctx.dock.visible = not active
	ctx.visuals.visible = not active
	ctx.cam.min_dist = DIST_LOW if active else HomeEditorCamera.MIN_DIST
	ctx.cam.pitch_min = PITCH_LOW if active else HomeEditorCamera.PITCH_MIN
	if active:
		ctx.clear_selection()


## Keys and mouse while in photo mode; true when handled (the editor tools get nothing).
func handle(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k != null:
		if not k.pressed or k.echo:
			return true
		match k.physical_keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				shoot.call_deferred()
			KEY_H, KEY_ESCAPE:
				toggle()
		return true
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if mb.pressed:
			var dir := -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			ctx.cam.zoom_step(dir, mb.position)
		return true
	return ctx.cam.handle_input(event) or mb != null


## Takes the picture of the room as it looks now and keeps it as the home picture.
func shoot() -> void:
	await RenderingServer.frame_post_draw
	var img := ctx.cam.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(DIR)
	last_path = path_of(str(ctx.state.get("typ", "")))
	if img.save_png(last_path) == OK:
		var stamp := (
			"%s/%s_%d.png"
			% [DIR, last_path.get_file().get_basename(), int(Time.get_unix_time_from_system())]
		)
		img.save_png(stamp)
	ctx.dock.visible = true
	ctx.dock.toast("Wohnungsbild gespeichert")
	await ctx.dock.get_tree().create_timer(1.2).timeout
	ctx.dock.visible = not active
