class_name ShopPreview
extends TextureRect
## Small picture of the house with its signs in the shop window: the whole front, or close to
## the sign being edited. Drawn anew only when something changed.

## Pixels per unit of the window, so the lettering stays readable.
const SHARP := 4
## Camera: where it looks (height above ground), its distance from there, angle of view.
const WHOLE := [5.0, Vector3(6.5, 0.8, -17.0), 34.0]
const FRONT := [3.3, Vector3(3.2, 0.2, -11.5), 30.0]
const SIDE := [6.4, Vector3(7.5, -1.0, -12.5), 30.0]
## Width of a house (m) that fits the distances above.
const USUAL := 11.0
const FARTHEST := 2.6

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _model := MeshInstance3D.new()
var _signs: ShopSigns


func _init() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_view.add_child(_sky())
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-45.0, 215.0, 0.0)
	moon.light_energy = 0.55
	_view.add_child(moon)
	_view.add_child(_camera)
	_view.add_child(_model)
	_signs = ShopSigns.create(CityNeon._sign_material(), CityNeon._material(CityNeon.POOL_SHADER))
	if _signs != null:
		_view.add_child(_signs)


func set_size_px(size_px: Vector2) -> void:
	custom_minimum_size = size_px
	_view.size = Vector2i(size_px) * SHARP


func _ready() -> void:
	texture = _view.get_texture()


## Shows the shop of [param edit]; [param side] "" = the whole front.
func show_shop(edit: ShopEdit, side: String) -> void:
	_model.mesh = BuildingAssets.near_mesh(edit.model())
	var p := GlbPlacement.new()
	p.group = edit.key.get_slice("/", 0)
	p.model = edit.model().get_slice("/", 1)
	# The house stands at the origin; what its place decides is written out.
	p.shop = edit.shop_as_changes()
	if _signs != null:
		_signs.sync([p])
	_aim(edit.key, side)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _aim(key: String, side: String) -> void:
	var rect := BuildingAssets.rect(key)
	var letters := BuildingAssets.lettering(key)
	var how: Array = {"": WHOLE, ShopMotifs.FRONT: FRONT, ShopMotifs.SIDE: SIDE}[side]
	var at := Vector3(rect.get_center().x, how[0], rect.position.y)
	if side == ShopMotifs.FRONT and letters.has_volume():
		at.x = letters.get_center().x
		at.y = letters.get_center().y
	var far := clampf(rect.size.x / USUAL, 1.0, FARTHEST)
	_camera.fov = how[2]
	_camera.position = at + (how[1] as Vector3) * far
	_camera.look_at_from_position(_camera.position, at)


static func _sky() -> WorldEnvironment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = NeonPalette.NIGHT_SKY.lerp(NeonPalette.HORIZON_GLOW, 0.35)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = NeonPalette.MOON
	env.ambient_light_energy = 0.55
	env.glow_enabled = true
	var out := WorldEnvironment.new()
	out.environment = env
	return out
