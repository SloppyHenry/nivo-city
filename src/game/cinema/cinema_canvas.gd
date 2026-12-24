class_name CinemaCanvas
extends MeshInstance3D
## The running film in front of the still picture of a screen: flat or curved like the screen,
## with black bars where the formats differ. Hidden, the still picture of the model shows.

## Distance to the wall (m), so the two never flicker.
const GAP := 0.04
const STEPS := 24
const SHADER := preload("res://src/game/cinema/cinema_canvas.gdshader")
const FILM_ASPECT := 16.0 / 9.0

var _look := ShaderMaterial.new()


func _init() -> void:
	name = "Leinwand"
	_look.shader = SHADER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	visible = false


## Hangs the canvas in front of the screen of [param hall] (world space).
func hang(hall: CinemaPlaces.Hall) -> void:
	mesh = build(hall)
	material_override = _look
	_look.set_shader_parameter(&"fit", fit_of(hall))
	transform = hall.transform


func show_film(film: Texture2D) -> void:
	visible = film != null
	_look.set_shader_parameter(&"film", film)


## Size of the screen in pictures; negative width in a mirrored building, so the film is not.
static func fit_of(hall: CinemaPlaces.Hall) -> Vector2:
	var aspect := hall.size.x / hall.size.y
	var side := -1.0 if hall.transform.basis.determinant() < 0.0 else 1.0
	return Vector2(maxf(aspect / FILM_ASPECT, 1.0) * side, maxf(FILM_ASPECT / aspect, 1.0))


## The surface in model space; u runs from left to right as the audience sees it.
static func build(hall: CinemaPlaces.Hall) -> ArrayMesh:
	var right := -hall.facing.cross(Vector3.UP)
	var steps := STEPS if hall.radius > 0.0 else 1
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in steps + 1:
		var u := float(i) / steps
		var side := (u - 0.5) * hall.size.x
		var depth := GAP
		if hall.radius > 0.0:
			depth += hall.radius - sqrt(maxf(hall.radius * hall.radius - side * side, 0.0))
		for v: float in [0.0, 1.0]:
			tool.set_uv(Vector2(u, v))
			tool.set_normal(hall.facing)
			var up := Vector3.UP * (0.5 - v) * hall.size.y
			tool.add_vertex(hall.center + right * side + up + hall.facing * depth)
	return tool.commit()
