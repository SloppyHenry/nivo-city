class_name LampLight
extends RefCounted
## Tells the shaders of the vehicles where street lamps stand (lamp_light.gdshaderinc), so that
## a car below a lamp is lit like the ground around it: a grid with the lamps around every cell.

const OVERLAY: Shader = preload("res://assets/shaders/lamp_light_overlay.gdshader")
## Edge of a cell (m), lamps per cell and reach of a lamp (m), as in the shader.
const CELL := 12.0
const PER_CELL := 4
const REACH := 6.5
## Values per lamp: place and packed color.
const PARTS := 4

## The grid belongs to the texture as long as the shaders read it.
static var _texture: ImageTexture = null


## The lamps with their light spots at [param places], [param colors] per lamp.
static func show(places: Array[Transform3D], colors: Array[Color]) -> void:
	if places.is_empty():
		clear()
		return
	var area := Rect2(_flat(places[0]), Vector2.ZERO)
	for place: Transform3D in places:
		area = area.expand(_flat(place))
	area = area.grow(REACH)
	var size := Vector2i((area.size / CELL).ceil())
	var image := Image.create_from_data(
		size.x * PER_CELL,
		size.y,
		false,
		Image.FORMAT_RGBAF,
		cells(places, colors, area.position, size).to_byte_array()
	)
	_texture = ImageTexture.create_from_image(image)
	RenderingServer.global_shader_parameter_set(&"lamp_cells", _texture.get_rid())
	RenderingServer.global_shader_parameter_set(
		&"lamp_grid", Vector4(area.position.x, area.position.y, CELL, size.x)
	)


## Lets the lamps shine on the solid parts of [param car], whose materials do not know them: each
## gets a last pass in its own color. Again after a new paint.
static func lay_on(car: Node3D) -> void:
	for part: Node in car.find_children("*", "MeshInstance3D", true, false):
		var mi := part as MeshInstance3D
		for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var mat := mi.get_active_material(s) as BaseMaterial3D
			if mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				_lay_over(mat)


## The pass comes after a vinyl ([CarLook]).
static func _lay_over(mat: BaseMaterial3D) -> void:
	var last: Material = mat
	while last.next_pass != null and not is_pass(last.next_pass):
		last = last.next_pass
	var color := Color(0.5, 0.5, 0.5) if mat.albedo_texture != null else mat.albedo_color
	var old := last.next_pass as ShaderMaterial
	if old != null and old.get_shader_parameter(&"color") == color:
		return
	var light := ShaderMaterial.new()
	light.shader = OVERLAY
	light.set_shader_parameter(&"color", color)
	last.next_pass = light


## Is [param mat] the light of the lamps on a material?
static func is_pass(mat: Material) -> bool:
	return mat is ShaderMaterial and (mat as ShaderMaterial).shader == OVERLAY


## No lamps any more.
static func clear() -> void:
	RenderingServer.global_shader_parameter_set(&"lamp_grid", Vector4(0.0, 0.0, 1.0, 0.0))
	_texture = null


## Up to [constant PER_CELL] lamps per cell, one after the other; unused ones stay zero.
static func cells(
	places: Array[Transform3D], colors: Array[Color], corner: Vector2, size: Vector2i
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(size.x * size.y * PER_CELL * PARTS)
	var used := PackedByteArray()
	used.resize(size.x * size.y)
	for i: int in places.size():
		var at := _flat(places[i]) - corner
		var from := Vector2i(((at - Vector2.ONE * REACH) / CELL).floor()).max(Vector2i.ZERO)
		var to := Vector2i(((at + Vector2.ONE * REACH) / CELL).floor()).min(size - Vector2i.ONE)
		for y: int in range(from.y, to.y + 1):
			for x: int in range(from.x, to.x + 1):
				var cell := y * size.x + x
				if used[cell] >= PER_CELL:
					continue
				var k := (cell * PER_CELL + used[cell]) * PARTS
				out[k] = places[i].origin.x
				out[k + 1] = places[i].origin.y
				out[k + 2] = places[i].origin.z
				out[k + 3] = float(colors[i].to_rgba32() >> 8)
				used[cell] += 1
	return out


static func _flat(place: Transform3D) -> Vector2:
	return Vector2(place.origin.x, place.origin.z)
