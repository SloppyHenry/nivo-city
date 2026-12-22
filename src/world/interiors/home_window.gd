class_name HomeWindow
extends Node3D
## The windows of the own apartment. The apartment stands apart from the city (it is larger
## than its unit), so its panes show a picture taken at the real place: a camera in front of
## the facade renders the city into a small texture, twice a second and only while someone
## can see the pane. The shader looks the picture up by viewing direction.

const SHADER := preload("res://src/world/interiors/home_window.gdshader")
## Material of the panes in the apartment models.
const PANE := "vx_neon_9fe6ff"
const SIZE := Vector2i(960, 540)
## tan of half the opening angle of the picture (width, height).
const SPREAD := Vector2(1.6, 0.9)
const REFRESH_S := 0.5
const FAR := 1200.0

var _view := SubViewport.new()
var _cam := Camera3D.new()
var _since := INF


## Gives the panes of [param room] the view from [param from]: eye in front of the facade,
## looking along -z (global). Null if the room has no panes.
static func attach(room: InteriorRoom, from: Transform3D) -> HomeWindow:
	var win := HomeWindow.new()
	win.name = "Fensterblick"
	if win._dress(room) == 0:
		win._cam.free()
		win._view.free()
		win.free()
		return null
	win._cam.transform = from
	room.add_child(win)
	return win


func _ready() -> void:
	_view.size = SIZE
	_view.use_hdr_2d = true
	_view.msaa_3d = Viewport.MSAA_DISABLED
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	_cam.fov = rad_to_deg(atan(SPREAD.y)) * 2.0
	_cam.near = 0.1
	_cam.far = FAR
	_cam.set_cull_mask_value(SnowShelter.PASS_LAYER, false)
	_cam.current = true
	_view.add_child(_cam)
	add_child(_view)
	LodSwitch.watch_from = _cam.position


func _exit_tree() -> void:
	LodSwitch.watch_from = Vector3.INF


func _process(delta: float) -> void:
	_since += delta
	if _since < REFRESH_S:
		return
	_since = 0.0
	_copy_air()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## The city's air for the window camera. Without the effects that build up over many frames
## (volumetric fog, reflections): this camera only draws single ones. Without tone mapping, glow
## and grading: the player's camera applies those to the pane like to everything else.
func _copy_air() -> void:
	var city := get_world_3d().environment
	if city == null:
		return
	if _cam.environment == null:
		_cam.environment = city.duplicate() as Environment
		_cam.environment.volumetric_fog_enabled = false
		_cam.environment.ssr_enabled = false
		_cam.environment.ssao_enabled = false
		_cam.environment.glow_enabled = false
		_cam.environment.adjustment_enabled = false
		_cam.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_cam.environment.tonemap_exposure = 1.0
	_cam.environment.fog_enabled = city.fog_enabled
	_cam.environment.fog_density = city.fog_density
	_cam.environment.fog_depth_end = city.fog_depth_end


## Puts the picture on every pane surface; number of panes.
func _dress(room: InteriorRoom) -> int:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("view", _view.get_texture())
	mat.set_shader_parameter("spread", SPREAD)
	var count := 0
	for node: Node in room.floor_node().get_children():
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s)
			if base != null and base.resource_name == PANE:
				mi.set_surface_override_material(s, mat)
				count += 1
	return count
