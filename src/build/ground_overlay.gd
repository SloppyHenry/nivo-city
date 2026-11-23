class_name GroundOverlay
extends MeshInstance3D
## Boden-Überlagerung: ein Quad über der ganzen Karte, eine Textur (8-m-Texel) mit
## Gebietsfarben und Wasser, Raster und Pinselkreis im Shader. Ein/Aus über [member visible].

const SHADER := preload("res://src/build/ground_overlay.gdshader")
## Kantenlänge eines Texels in m.
const TEXEL := 8.0
## Höhe über dem Boden in m (über Asphalt und Gehweg).
const LIFT := 0.05

var _mat := ShaderMaterial.new()
var _rect := Rect2()


## Baut Quad und Textur aus [map] (Grenzen, Gebiete, Kanal).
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


## Pinselkreis an [p] (xz) mit [radius] m; Radius 0 blendet ihn aus.
func set_brush(p: Vector2, radius: float) -> void:
	_mat.set_shader_parameter("brush", Vector3(p.x, p.y, radius))


## Zeichnet Gebiete und Kanal in ein Bild über [member _rect].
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


## Info-Ansicht „Viertel“: Gebietsfarben ein/aus (dezent, Deckkraft ≤ 0,2).
func set_areas_visible(on: bool) -> void:
	_mat.set_shader_parameter("area_mix", 1.0 if on else 0.0)
