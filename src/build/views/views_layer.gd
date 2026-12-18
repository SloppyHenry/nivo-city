class_name ViewsLayer
extends Node3D
## 3D part of the editor views ([BuildViews]): a surface on the grid mesh of the
## [GroundOverlay] (same height texture, own shader and cell raster), ribbons over the
## streets ([ViewLines]) and height or quarter names as [Label3D]s. Emits [signal tick]
## every frame so the RefCounted controller can follow edits.

signal tick

const SHADER := preload("res://src/build/views/view_overlay.gdshader")
## Labels farther away than this (m) are not drawn (keeps draw calls low).
const LABEL_RANGE := 2500.0
const LABEL_PIXEL := 0.0016

var ground: GroundOverlay
var surface := MeshInstance3D.new()
var lines := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _img: Image
var _tex: ImageTexture
## Label groups by key (contour tile or "viertel").
var _labels := {}


func _ready() -> void:
	surface.name = "Ansicht"
	_mat.shader = SHADER
	_mat.render_priority = 1
	surface.material_override = _mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	lines.name = "AnsichtLinien"
	lines.material_override = ViewLines.material()
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	var e := NeonPalette.VIEW_STEPS
	_mat.set_shader_parameter("steps", PackedColorArray(e))
	_mat.set_shader_parameter("minor_step", ViewCatalog.MINOR)
	_mat.set_shader_parameter("major_step", ViewCatalog.MAJOR)
	_mat.set_shader_parameter("sink_min", ViewCatalog.SINK_MIN / ViewCatalog.SINK_MAX)
	set_mode(0)


func _process(_delta: float) -> void:
	tick.emit()


## Follows the ground overlay's mesh and height texture (they change with the terrain).
func sync_ground() -> void:
	if ground == null:
		return
	if surface.mesh != ground.mesh:
		surface.mesh = ground.mesh
	surface.transform = ground.transform
	var gm := ground.material_override as ShaderMaterial
	if gm != null:
		_mat.set_shader_parameter("heights", gm.get_shader_parameter("heights"))
		_mat.set_shader_parameter("field_rect", gm.get_shader_parameter("field_rect"))


func set_mode(mode: int) -> void:
	_mat.set_shader_parameter("mode", mode)
	surface.visible = mode > 0


func mode() -> int:
	return int(_mat.get_shader_parameter("mode"))


## Colors of the current view: [param extra] up to four, [param quarters] up to 16.
func set_colors(extra: Array[Color], quarters: Array[Color] = []) -> void:
	var ex := PackedColorArray(extra)
	ex.resize(4)
	_mat.set_shader_parameter("extra", ex)
	var q := PackedColorArray(quarters)
	q.resize(16)
	_mat.set_shader_parameter("quarters", q)


## New raster [param img] over the world rect [param rect].
func set_raster(img: Image, rect: Rect2) -> void:
	_img = img
	if (
		_tex == null
		or _tex.get_size() != Vector2(img.get_size())
		or _tex.get_format() != img.get_format()
	):
		_tex = ImageTexture.create_from_image(img)
		_mat.set_shader_parameter("data", _tex)
		_mat.set_shader_parameter("data_smooth", _tex)
	else:
		_tex.update(img)
	_mat.set_shader_parameter(
		"data_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
	)


## Writes [param sub] into the raster at cell [param at] and uploads it.
func patch_raster(sub: Image, at: Vector2i) -> void:
	if _img == null or _tex == null:
		return
	_img.blit_rect(sub, Rect2i(Vector2i.ZERO, sub.get_size()), at)
	_tex.update(_img)


func raster() -> Image:
	return _img


func set_lines(v: ViewLines) -> void:
	lines.mesh = null if v == null or v.is_empty() else v.mesh()


## Replaces the label group [param key]: one [Label3D] per [code][Vector3, text][/code].
func set_labels(key: Variant, items: Array, color: Color) -> void:
	drop_labels(key)
	var group: Array[Label3D] = []
	for it: Array in items:
		var l := Label3D.new()
		l.text = str(it[1])
		l.position = it[0]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.fixed_size = true
		l.pixel_size = LABEL_PIXEL
		l.font_size = 22
		l.outline_size = 8
		l.modulate = color
		l.outline_modulate = NeonPalette.NIGHT_SKY
		l.no_depth_test = true
		l.render_priority = 3
		l.visibility_range_end = LABEL_RANGE
		add_child(l)
		group.append(l)
	_labels[key] = group


func drop_labels(key: Variant) -> void:
	for l: Label3D in _labels.get(key, []):
		l.queue_free()
	_labels.erase(key)


func clear_labels() -> void:
	for key: Variant in _labels.keys():
		drop_labels(key)


func label_count() -> int:
	var n := 0
	for g: Array in _labels.values():
		n += g.size()
	return n
