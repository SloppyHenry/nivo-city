class_name SnowShelter
extends Node
## Where rain and snow cannot fall: an orthographic camera looks down on the city around
## the player and a full-screen pass turns its depth into the height of the
## topmost surface (snow_shelter.gdshader). The map goes to the shaders as
## snow_shelter_map / snow_shelter_rect; ground more than SHELTER_M below that
## height (under tree crowns, bridges, canopies) stays free of snow
## (weather_snow.gdshaderinc), flakes and drops vanish below it (precipitation.gdshader).
## Whatever moves is left out ([method skip]): a bus would leave a bare black patch behind.
## The city hides the shell of a building while the player is inside; its room therefore
## brings a roof only this camera sees ([method cover_room]).
## The map is taken again only when the camera has moved [constant RETAKE_M] or something
## calls [method renew].

const GROUP := &"snow_shelter"
const SIZE := 512
const METERS := 192.0
const RETAKE_M := 32.0
## A change of height (m) that also needs a new map.
const RETAKE_Y := 100.0
## The first maps may miss houses that are still loading: taken again after these times (s).
const AGAIN_S: Array[float] = [2.0, 8.0, 25.0]
## Height of the camera above the map centre and depth range in m.
const LIFT := 300.0
const FAR := 600.0
## A room's roof sits this far (m) above its ceiling in the map: drops and flakes may sink
## into a roof and a rain streak is 0.7 m long, so they would hang below the ceiling.
const ROOM_LIFT := 0.9
## Render layer of the depth pass quad and the extra roofs (only this camera sees it).
const PASS_LAYER := 20
## Render layer of everything that moves (all cameras but this one see it).
const MOVING_LAYER := 16
const SHADER: Shader = preload("res://assets/shaders/snow_shelter.gdshader")

## Rain, snowfall or snow cover 0..1, set by [WeatherView]; in dry weather nothing is taken.
var weather := 0.0
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _quad := MeshInstance3D.new()
var _centre := Vector2(INF, INF)
var _height := 0.0
var _again := AGAIN_S.duplicate()
var _age := 0.0


## Leaves the drawn parts under [param root] out of the map.
static func skip(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).layers = 1 << (MOVING_LAYER - 1)
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).layers = 1 << (MOVING_LAYER - 1)


## Gives [param room] a roof that only this camera sees: the far mesh of the city building
## [param key] as it stands (open yards stay open), without a key a plain lid over
## [param model] (apartments stand apart from the city).
static func cover_room(room: Node3D, model: InteriorModel, key: String) -> void:
	var roof := MeshInstance3D.new()
	roof.name = "Wetterdach"
	if key.is_empty():
		var lid := BoxMesh.new()
		lid.size = Vector3(model.bounds.size.x, 0.1, model.bounds.size.z)
		roof.mesh = lid
		var top := model.bounds.size.y * 0.5 + ROOM_LIFT
		roof.position = model.bounds.get_center() + Vector3.UP * top
	else:
		roof.mesh = BuildingAssets.far_mesh(key)
		roof.position = Vector3.UP * ROOM_LIFT
	roof.layers = 1 << (PASS_LAYER - 1)
	roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(roof)
	if room.is_inside_tree():
		room.get_tree().call_group(GROUP, &"renew")


## A roof that only this camera sees, in the shape of [param mesh] with its back sides drawn as
## well: a tunnel has faces to its inside only, so from above there would be nothing.
static func lid_over(mesh: Mesh) -> MeshInstance3D:
	var both := StandardMaterial3D.new()
	both.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lid := MeshInstance3D.new()
	lid.name = "Wetterdach"
	lid.mesh = mesh
	lid.material_override = both
	lid.layers = 1 << (PASS_LAYER - 1)
	lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return lid


## Takes the map again with the next frame.
func renew() -> void:
	_centre = Vector2(INF, INF)


func _ready() -> void:
	add_to_group(GROUP)
	_vp.size = Vector2i(SIZE, SIZE)
	_vp.use_hdr_2d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.world_3d = get_viewport().world_3d
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_vp)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = METERS
	_cam.near = 0.5
	_cam.far = FAR
	_cam.cull_mask = 0xFFFFF & ~(1 << (MOVING_LAYER - 1))
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	_cam.environment = env
	_cam.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	_vp.add_child(_cam)
	var plane := QuadMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_quad.mesh = plane
	_quad.layers = 1 << (PASS_LAYER - 1)
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("far", FAR)
	_quad.material_override = mat
	_cam.add_child(_quad)
	_quad.position = Vector3(0.0, 0.0, -1.0)
	RenderingServer.global_shader_parameter_set(&"snow_shelter_map", _vp.get_texture())


func _process(delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	if main == null or main == _cam:
		return
	# The pass quad belongs to the shelter camera only.
	main.set_cull_mask_value(PASS_LAYER, false)
	if weather <= 0.02:
		return
	_age += delta
	if not _again.is_empty() and _age > _again[0]:
		_again.remove_at(0)
		renew()
	var at := Vector2(main.global_position.x, main.global_position.z)
	var y := main.global_position.y
	if at.distance_to(_centre) < RETAKE_M and absf(y - _height) < RETAKE_Y:
		return
	_height = y
	_centre = (at / 4.0).round() * 4.0
	_cam.global_position = Vector3(_centre.x, y + LIFT, _centre.y)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# x0, z0 of the map, size in m, camera height (depth = height of the camera - depth).
	RenderingServer.global_shader_parameter_set(
		&"snow_shelter_rect",
		Vector4(_centre.x - METERS * 0.5, _centre.y - METERS * 0.5, METERS, _cam.global_position.y)
	)
