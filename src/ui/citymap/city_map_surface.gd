class_name CityMapSurface
extends SubViewport
## The city map as a picture, north up: drawn again only when the view changes, otherwise the
## last picture stays. Every map has its own surface over the shared [CityMapData].

const LINES := preload("res://src/ui/citymap/city_line.gdshader")
const WATER := preload("res://src/ui/citymap/city_water.gdshader")
## Largest side of the picture (px).
const MAX_SIDE := 4096

## Counts the pictures drawn (tests and measurements).
var drawn := 0
var _root := Node2D.new()
var _back := ColorRect.new()
var _materials: Array[ShaderMaterial] = []
var _shown: Array = []


func _init() -> void:
	name = "Kartenbild"
	disable_3d = true
	msaa_2d = Viewport.MSAA_4X
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_back.color = MapPalette.GROUND
	add_child(_back)
	add_child(_root)


## Shows [param data] from now on; [param flat]: houses never get a height.
func use(data: CityMapData, flat := false) -> void:
	for c: Node in _root.get_children():
		_root.remove_child(c)
		c.free()
	_materials.clear()
	_shown = []
	if data == null:
		return
	_add_mesh(data.ground)
	if data.water != null:
		_add_water(data)
	_add_mesh(data.base)
	_add_mesh(data.houses_flat if flat else data.houses)
	_add_mesh(data.city)


## Draws the world around [param middle] with [param scale] pixels per metre onto [param area]
## pixels, on a screen [param ui] times as large as 1280 × 720. True if it drew anew.
func show_view(middle: Vector2, scale: float, area: Vector2i, ui: float) -> bool:
	area = area.clampi(2, MAX_SIDE)
	var key := [middle, scale, area, ui]
	if key == _shown:
		return false
	_shown = key
	drawn += 1
	if size != area:
		size = area
	_back.size = area
	_root.transform = Transform2D(
		0.0, Vector2(scale, scale), 0.0, Vector2(area) * 0.5 - middle * scale
	)
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter(&"ppm", scale / ui)
	render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func _add_mesh(mesh: ArrayMesh) -> void:
	if mesh == null:
		return
	var node := MeshInstance2D.new()
	node.mesh = mesh
	node.material = _material(LINES)
	_root.add_child(node)


func _add_water(data: CityMapData) -> void:
	var node := TextureRect.new()
	node.texture = data.water
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.position = data.water_box.position
	node.size = data.water_box.size
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var mat := _material(WATER)
	mat.set_shader_parameter(&"reach", CityMapData.REACH)
	mat.set_shader_parameter(&"water", MapPalette.WATER)
	mat.set_shader_parameter(&"rim", MapPalette.WATER_RIM)
	mat.set_shader_parameter(&"glow", MapPalette.WATER_GLOW)
	mat.set_shader_parameter(&"shore", MapPalette.SHORE)
	node.material = mat
	_root.add_child(node)


func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_materials.append(mat)
	return mat


## Window pixels per canvas pixel of [param item] (the interface is drawn enlarged).
static func pixels(item: CanvasItem) -> float:
	return maxf(item.get_viewport().get_final_transform().get_scale().x, 0.01)
