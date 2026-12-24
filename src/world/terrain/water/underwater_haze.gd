class_name UnderwaterHaze
extends MeshInstance3D
## The look below the water surface for one camera ([WaterQuery]): haze, water line, surface
## from below, light on the ground ([code]underwater_look.gdshader[/code]). Hangs under the
## camera and costs nothing while the camera is above water (hidden, no screen copy). While
## under, it also runs the world below ([UnderwaterWorld]): sound, ground, life, weather.

signal submerged_changed(on: bool)

const SHADER := preload("res://src/world/terrain/water/underwater_look.gdshader")
## Distance of the quad in front of the camera (just past the near plane).
const AHEAD := 0.06
## Lighter than the surface, so a figure stands out against the haze.
const LIFT := 0.12
## The camera leaves the water layer out up to this far above the surface (m).
const HIDE_ABOVE := 0.03
## Drawn after the water surface and everything else see-through.
const PRIORITY := 100

## Eased amount below water, 0 … 1.
var under := 0.0
## True while the camera's eye is below the surface.
var submerged := false
## Figure that blows bubbles while diving (optional).
var diver: Node3D
var world: UnderwaterWorld
var _mat: ShaderMaterial
var _level := NAN


## Hangs the look under [param cam]; it switches itself on and off. [param body] is the
## figure for bubbles (or null).
static func attach(cam: Camera3D, body: Node3D = null) -> UnderwaterHaze:
	var h := UnderwaterHaze.new()
	h.name = "Unterwasser"
	h.diver = body
	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 4.0)
	h.mesh = quad
	h._mat = ShaderMaterial.new()
	h._mat.shader = SHADER
	h._mat.render_priority = PRIORITY
	h._colors()
	h.material_override = h._mat
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.extra_cull_margin = 16384.0
	h.position = Vector3(0.0, 0.0, -AHEAD)
	h.visible = false
	h.layers = 1 << (CityMirror.MOVER_LAYER - 1)
	cam.add_child(h)
	return h


## True at the full graphics stage (light shafts, more plants and particles).
static func full_quality() -> bool:
	return Settings.data.graphics.light_quality >= SettingsOptions.Quality.HIGH


func _colors() -> void:
	_mat.set_shader_parameter(&"tint", NeonPalette.WATER.lightened(LIFT))
	_mat.set_shader_parameter(&"deep_tint", NeonPalette.WATER.darkened(0.7))
	_mat.set_shader_parameter(&"silt", NeonPalette.SAND.lightened(0.15))
	_mat.set_shader_parameter(&"window_tint", NeonPalette.WATER_SPARK)
	_mat.set_shader_parameter(&"moon_tint", NeonPalette.MOON)
	_mat.set_shader_parameter(&"night_tint", NeonPalette.NIGHT_SKY.lerp(NeonPalette.WATER, 0.7))
	_mat.set_shader_parameter(&"city_warm", NeonPalette.WINDOW_WARM)
	_mat.set_shader_parameter(&"city_neon", NeonPalette.WINDOW_MAGENTA)


## Soft light of the glowing groups on ground, figures and haze around them.
func show_pools(reef: UnderwaterReef) -> void:
	_mat.set_shader_parameter(&"pool_at", reef.pools)
	_mat.set_shader_parameter(&"pool_color", reef.pool_colors)
	_mat.set_shader_parameter(&"pool_count", reef.pool_count)


func _ready() -> void:
	world = UnderwaterWorld.new()
	world.name = "Unterwasserwelt"
	world.haze = self
	add_child(world)


func _process(delta: float) -> void:
	var cam := get_parent() as Camera3D
	if cam == null:
		return
	var p := cam.global_position
	var s := WaterQuery.at(p)
	_level = WaterQuery.drawn_at(s.level)
	var half := cam.near * tan(deg_to_rad(cam.fov * 0.5))
	var low := p.y - half * 1.2
	var orbit := cam as OrbitCamera  # enclosed: in a tunnel or station, no water look there
	var seen := cam.current and cam.is_visible_in_tree() and not (orbit != null and orbit.enclosed)
	var target := 1.0 if seen and UnderwaterLine.needed(p.y, low, _level) else 0.0
	under = UnderwaterLine.ease(under, target, delta)
	visible = under > 0.0
	if visible:
		_mat.set_shader_parameter(&"level", UnderwaterLine.snap(_level, p.y))
		_mat.set_shader_parameter(&"under", under)
		_mat.set_shader_parameter(&"near_half", half)
		_mat.set_shader_parameter(&"full", 1.0 if full_quality() else 0.0)
	var now := seen and s.wet() and p.y < _level
	# The surface is drawn by the look from below; the camera leaves the water meshes (and the
	# mist on them) out from the line down, or they would cover the view under water.
	var hide := seen and s.wet() and p.y < _level + HIDE_ABOVE
	if cam.get_cull_mask_value(CityMirror.WATER_LAYER) == hide:
		cam.set_cull_mask_value(CityMirror.WATER_LAYER, not hide)
	if now != submerged:
		submerged = now
		submerged_changed.emit(now)
	world.follow(cam, s, submerged, delta)
