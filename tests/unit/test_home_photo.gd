extends "res://tests/test_case.gd"
## Photo mode of the furnishing editor: the surfaces go away, the camera may go lower and
## closer, and the keys of the mode are only its own (the editor tools get nothing).


func _photo() -> HomePhoto:
	var ctx := HomeEditorCtx.new()
	ctx.dock = HomeEditorDock.new()
	ctx.visuals = HomeEditorVisuals.new()
	ctx.cam = HomeEditorCamera.new()
	var photo := HomePhoto.new()
	photo.ctx = ctx
	return photo


func _key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.pressed = true
	return k


func test_toggle_hides_the_surfaces_and_frees_the_camera() -> void:
	var photo := _photo()
	var ctx := photo.ctx
	photo.toggle()
	assert_true(photo.active)
	assert_true(not ctx.dock.visible and not ctx.visuals.visible, "surfaces off")
	assert_true(ctx.cam.pitch_min < HomeEditorCamera.PITCH_MIN, "may look lower")
	assert_true(ctx.cam.min_dist < HomeEditorCamera.MIN_DIST, "may come closer")
	photo.toggle()
	assert_true(ctx.dock.visible and ctx.visuals.visible, "surfaces back")
	assert_eq(ctx.cam.pitch_min, HomeEditorCamera.PITCH_MIN)
	ctx.dock.free()
	ctx.visuals.free()
	ctx.cam.free()


func test_keys_belong_to_the_mode_and_escape_leaves() -> void:
	var photo := _photo()
	photo.toggle()
	assert_true(photo.handle(_key(KEY_Z)), "even unknown keys are swallowed")
	assert_true(photo.active)
	photo.handle(_key(KEY_ESCAPE))
	assert_true(not photo.active, "Esc leaves")
	photo.ctx.dock.free()
	photo.ctx.visuals.free()
	photo.ctx.cam.free()


func test_the_picture_file_belongs_to_the_room() -> void:
	var a := HomePhoto.path_of("wohnung:a@1")
	assert_eq(a, HomePhoto.path_of("wohnung:a@1"))
	assert_true(a != HomePhoto.path_of("wohnung:b@1"))
	assert_true(a.begins_with(HomePhoto.DIR) and a.ends_with(".png"))
