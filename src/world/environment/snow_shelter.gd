class_name SnowShelter
extends Node
## Where snow cannot fall: an orthographic camera looks down on the city around
## the player and a full-screen pass turns its depth into the height of the
## topmost surface (snow_shelter.gdshader). The map goes to the shaders as
## snow_shelter_map / snow_shelter_rect; a spot more than SHELTER_M below that
## height (under tree crowns, bridges, canopies) stays free of snow
## (weather_snow.gdshaderinc). Cars and people are lower than SHELTER_M, so a
## car that happened to stand there when the map was taken leaves no hole.
## The map is taken again only when the camera has moved [constant RETAKE_M].

const SIZE := 256
const METERS := 128.0
const RETAKE_M := 16.0
## Height of the camera above the map centre and depth range in m.
const LIFT := 300.0
const FAR := 600.0
## Render layer of the depth pass quad (only this camera sees it).
const PASS_LAYER := 20
const SHADER: Shader = preload("res://assets/shaders/snow_shelter.gdshader")

## Snow cover 0..1, set by [WeatherView]; without snow nothing is taken.
var cover := 0.0
var _vp := SubViewport.new()
var _cam := Camera3D.new()
var _quad := MeshInstance3D.new()
var _centre := Vector2(INF, INF)


func _ready() -> void:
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
	_cam.cull_mask = 0xFFFFF  # all 20 layers incl. the pass quad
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


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	if main == null or main == _cam:
		return
	# The pass quad belongs to the shelter camera only.
	main.set_cull_mask_value(PASS_LAYER, false)
	if cover <= 0.03:
		return
	var at := Vector2(main.global_position.x, main.global_position.z)
	if at.distance_to(_centre) < RETAKE_M:
		return
	_centre = (at / 4.0).round() * 4.0
	_cam.global_position = Vector3(_centre.x, main.global_position.y + LIFT, _centre.y)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# x0, z0 of the map, size in m, camera height (depth = height of the camera - depth).
	RenderingServer.global_shader_parameter_set(
		&"snow_shelter_rect",
		Vector4(_centre.x - METERS * 0.5, _centre.y - METERS * 0.5, METERS, _cam.global_position.y)
	)
