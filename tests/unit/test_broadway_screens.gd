extends "res://tests/test_case.gd"
## Screens of the Broadway islands: channels, shape of the panels, coming and going of the clips.

const ISLAND := "broadway/insel_flach"
const BILLBOARD := "broadway/werbetafel_16x9"


func _root(key: String) -> Node3D:
	return (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D


func test_every_channel_has_its_pictures() -> void:
	for path: String in BroadwayClips.paths():
		assert_true(ResourceLoader.exists(path), path)
	var palette := load(BroadwayScreens.DIR + "palette.png") as Texture2D
	assert_eq(palette.get_size(), Vector2(32, 4 * BroadwayScreens.CHANNELS.size()))


func test_every_screen_of_the_models_has_a_channel() -> void:
	for key: String in [ISLAND, BILLBOARD]:
		var root := _root(key)
		var made := BroadwayScreens.apply(root)
		assert_true(made.size() > 0, key)
		for m: ShaderMaterial in made:
			var channel := m.resource_name.get_slice("_", 1)
			if m.shader == BroadwayScreens.SCREEN_SHADER:
				assert_true(BroadwayScreens.CHANNELS.has(channel), channel)
		root.free()


func test_shape_of_a_billboard() -> void:
	var root := _root(BILLBOARD)
	for m: ShaderMaterial in BroadwayScreens.apply(root):
		var aspects: PackedFloat32Array = m.get_shader_parameter(&"aspects")
		assert_almost_eq(aspects[0], 16.0 / 9.0, 0.15)
	root.free()


func test_panel_size_from_a_plain_quad() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(6.0, 2.0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, quad.get_mesh_arrays())
	assert_almost_eq((PanelSizes.of(mesh, 0)[0] as Vector2).x, 6.0, 0.001)
	assert_almost_eq((PanelSizes.of(mesh, 0)[0] as Vector2).y, 2.0, 0.001)


func test_clips_come_near_the_screens_and_go_again() -> void:
	var before: bool = Settings.data.display.reduce_flashing
	Settings.data.display.reduce_flashing = false
	var root := _root(BILLBOARD)
	var clips := BroadwayClips.new()
	var made := BroadwayScreens.apply(root)
	clips.add(made, Vector3.ZERO)
	var size: float = made[0].get_meta(BroadwayScreens.SIZE)
	var reach := BroadwayClips.reach_of(size)
	var gone := reach * BroadwayClips.GONE / BroadwayClips.NEAR
	clips.update(Vector3(gone + 10.0, 2.0, 0.0))
	assert_false(clips.is_playing(), "far away")
	_wait_for(clips, Vector3(20.0, 2.0, 0.0))
	assert_true(clips.is_playing(), "near")
	assert_true(made[0].get_shader_parameter(&"clip_b") is Texture2D)
	clips.update(Vector3(gone - 10.0, 2.0, 0.0))
	assert_true(clips.is_playing(), "stay a little longer")
	clips.update(Vector3(gone + 10.0, 2.0, 0.0))
	assert_false(clips.is_playing(), "left")
	assert_eq(made[0].get_shader_parameter(&"clip_b"), null)
	Settings.data.display.reduce_flashing = true
	clips.update(Vector3.ZERO)
	assert_false(clips.is_playing(), "stills with the option against flashing light")
	Settings.data.display.reduce_flashing = before
	clips.free()
	root.free()


func test_a_big_screen_plays_from_further_off() -> void:
	assert_eq(BroadwayClips.reach_of(4.0), BroadwayClips.NEAR)
	assert_true(BroadwayClips.reach_of(16.0) > BroadwayClips.reach_of(10.0))
	assert_eq(BroadwayClips.reach_of(100.0), BroadwayClips.FARTHEST)


func _wait_for(clips: BroadwayClips, eye: Vector3) -> void:
	for i: int in 400:
		clips.update(eye)
		if clips.is_playing():
			return
		OS.delay_msec(10)
