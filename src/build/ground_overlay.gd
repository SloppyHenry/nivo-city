class_name GroundOverlay
extends MeshInstance3D
## Ground overlay: one quad over the whole map, one texture (8 m texels) with
## area colors and water, grid and brush circle in the shader. On/off via [member visible].
## With [method set_ground] the quad is a grid on the terrain cell centers and the shader lifts
## it by a height texture, so grid and brush ring lie on the surface instead of inside hills.

const SHADER := preload("res://src/build/ground_overlay.gdshader")
## Edge length of a texel in m.
const TEXEL := 8.0
## Height above the ground in m (above asphalt and sidewalk).
const LIFT := 0.05
## Lift above the terrain in m (terrain is linear between cell centers, streets sit on top).
const TERRAIN_LIFT := 0.35
## Shortest time between two height texture uploads while painting, in ms.
const GROUND_EVERY_MS := 50

var _mat := ShaderMaterial.new()
var _rect := Rect2()
var _field: HeightField
var _ground_tex: ImageTexture
var _ground_dirty := false
var _ground_at := 0


## Builds quad and texture from [map] (bounds, areas, canal).
func build(map: MapData) -> void:
	_rect = map.bounds.grow(64.0)
	var quad := PlaneMesh.new()
	quad.size = _rect.size
	mesh = quad
	position = Vector3(_rect.get_center().x, LIFT, _rect.get_center().y)
	_mat.shader = SHADER
	_mat.set_shader_parameter(
		"map_rect", Vector4(_rect.position.x, _rect.position.y, _rect.size.x, _rect.size.y)
	)
	_mat.set_shader_parameter("grid_color", NeonPalette.NEON_CYAN)
	_mat.set_shader_parameter("brush_color", NeonPalette.NEON_PINK)
	_mat.set_shader_parameter("areas", ImageTexture.create_from_image(_paint(map)))
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Brush circle at [p] (xz) with [radius] m; radius 0 hides it.
func set_brush(p: Vector2, radius: float) -> void:
	_mat.set_shader_parameter("brush", Vector3(p.x, p.y, radius))


## Draws areas and canal into an image covering [member _rect].
func _paint(map: MapData) -> Image:
	var w := maxi(1, ceili(_rect.size.x / TEXEL))
	var h := maxi(1, ceili(_rect.size.y / TEXEL))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for a: Dictionary in map.areas:
		_fill(
			img, MapGeometry.area_outline(a), MapGeometry.area_color(str(a.get("name", "")), 0.18)
		)
	if map.canal.size() == 4:
		var c := map.canal
		var water := NeonPalette.WATER_SPARK
		water.a = 0.18
		_fill(
			img,
			PackedVector2Array(
				[Vector2(c[0], c[1]), Vector2(c[2], c[1]), Vector2(c[2], c[3]), Vector2(c[0], c[3])]
			),
			water
		)
	return img


func _fill(img: Image, poly: PackedVector2Array, color: Color) -> void:
	if poly.size() < 3:
		return
	var box := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		box = box.expand(p)
	var x0 := clampi(floori((box.position.x - _rect.position.x) / TEXEL), 0, img.get_width() - 1)
	var x1 := clampi(ceili((box.end.x - _rect.position.x) / TEXEL), 0, img.get_width() - 1)
	var y0 := clampi(floori((box.position.y - _rect.position.y) / TEXEL), 0, img.get_height() - 1)
	var y1 := clampi(ceili((box.end.y - _rect.position.y) / TEXEL), 0, img.get_height() - 1)
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			var p := _rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * TEXEL
			if Geometry2D.is_point_in_polygon(p, poly):
				img.set_pixel(x, y, color)


## "Districts" info view: area colors on/off (subtle, opacity ≤ 0.2).
func set_areas_visible(on: bool) -> void:
	_mat.set_shader_parameter("area_mix", 1.0 if on else 0.0)


## Lays the overlay onto [param f]: grid mesh on the cell centers, heights from a texture.
func set_ground(f: HeightField) -> void:
	_field = f
	if f == null or mesh == null:
		return
	var a := f.cell_of(_rect.position.x, _rect.position.y)
	var b := f.cell_of(_rect.end.x, _rect.end.y)
	var lo := f.center_of(a.x, a.y)
	var hi := f.center_of(b.x, b.y)
	var quad := PlaneMesh.new()
	quad.size = hi - lo
	quad.subdivide_width = maxi(0, b.x - a.x - 1)
	quad.subdivide_depth = maxi(0, b.y - a.y - 1)
	mesh = quad
	position = Vector3((lo.x + hi.x) * 0.5, TERRAIN_LIFT, (lo.y + hi.y) * 0.5)
	var area := f.area()
	_mat.set_shader_parameter(
		"field_rect", Vector4(area.position.x, area.position.y, area.size.x, area.size.y)
	)
	_ground_tex = null
	_upload()


## Heights changed: the texture follows (at most every [constant GROUND_EVERY_MS] ms).
func mark_ground() -> void:
	_ground_dirty = true
	if Time.get_ticks_msec() - _ground_at >= GROUND_EVERY_MS:
		_upload()


func _process(_delta: float) -> void:
	if _ground_dirty and Time.get_ticks_msec() - _ground_at >= GROUND_EVERY_MS:
		_upload()


func _upload() -> void:
	_ground_dirty = false
	_ground_at = Time.get_ticks_msec()
	if _field == null:
		return
	var img := Image.create_from_data(
		_field.cols, _field.rows, false, Image.FORMAT_RF, _field.heights.to_byte_array()
	)
	if _ground_tex == null or _ground_tex.get_size() != Vector2(img.get_size()):
		_ground_tex = ImageTexture.create_from_image(img)
		_mat.set_shader_parameter("heights", _ground_tex)
	else:
		_ground_tex.update(img)
