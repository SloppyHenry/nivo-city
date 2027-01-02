class_name PavingRelief
extends RefCounted
## Relief of the sidewalk slabs ([code]paving_relief.gdshaderinc[/code]): stones of different
## height with deep joints, for every light. From light quality "high" on the joints near the camera
## are really deep (parallax), at "medium" only the slopes are left, "low" goes without.

const NATIVE := &"PavingNative"
const PARAMETER := &"paving_relief"
## Depth of the joints (m) and strength of the slopes.
const RELIEF := Vector2(0.035, 0.7)

## What the ground shows at light quality "high"; zero = no relief.
static var wanted := RELIEF

static var _texture: ImageTexture


static func put_on(mat: ShaderMaterial) -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	if not Settings.changed.is_connected(_on_settings):
		Settings.changed.connect(_on_settings)
	mat.set_shader_parameter("relief_tex", texture())
	show()


static func texture() -> ImageTexture:
	if _texture == null:
		var size := ClassDB.class_get_integer_constant(NATIVE, &"SIZE")
		var data: PackedByteArray = ClassDB.class_call_static(NATIVE, &"slabs")
		var image := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, data)
		image.generate_mipmaps()
		_texture = ImageTexture.create_from_image(image)
	return _texture


static func use(relief: Vector2) -> void:
	wanted = relief
	show()


static func show() -> void:
	RenderingServer.global_shader_parameter_set(
		PARAMETER, relief_at(Settings.data.graphics.light_quality)
	)


static func relief_at(quality: SettingsOptions.Quality) -> Vector2:
	if quality >= SettingsOptions.Quality.HIGH:
		return wanted
	if quality == SettingsOptions.Quality.MEDIUM:
		return Vector2(0.0, wanted.y)
	return Vector2.ZERO


static func _on_settings(section: StringName) -> void:
	if section == &"graphics":
		show()
