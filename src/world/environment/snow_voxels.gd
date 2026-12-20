class_name SnowVoxels
extends MeshInstance3D
## Snow as real voxel geometry near the camera: a square of [constant CELLS]²
## columns of [constant CELL] m. Each column stands on the street, sidewalk or
## terrain (heights baked on the CPU into a texture) and grows in steps of
## snow_voxels.gdshader as the cover rises, so the patch borders form little
## stairs; ruts of wheels and feet cut steps into it. Farther away the flat
## snow shading of the ground materials takes over.

const CELLS := 160
const CELL := 0.5
## The field moves along once the camera is this far from its centre.
const RECENTER_M := 6.0
## Shift the field ahead of the camera so snow reaches much further down the street.
const FORWARD_SHIFT_M := 16.0
## Height samples baked per frame (one sample costs about 8 µs).
const BAKE_PER_FRAME := 512
const SHADER: Shader = preload("res://assets/shaders/snow_voxels.gdshader")

## Snow cover 0..1, set by [WeatherView].
var cover := 0.0
var _road: RoadHeight = null
var _img: Image
var _tex: ImageTexture
var _origin := Vector2i.ZERO  # world cell index of column (0, 0)
var _pending_origin := Vector2i.ZERO
var _bake_at := -1  # next entry of _todo, -1 = idle
var _baking: Image
var _todo := PackedInt32Array()  # columns still to bake
var _has_field := false
var _mat := ShaderMaterial.new()


func _ready() -> void:
	name = "SchneeVoxel"
	mesh = _build_mesh()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	_img = Image.create(CELLS, CELLS, false, Image.FORMAT_RF)
	_tex = ImageTexture.create_from_image(_img)
	_mat.shader = SHADER
	_mat.set_shader_parameter("base_tex", _tex)
	_mat.set_shader_parameter("cells", float(CELLS))
	_mat.set_shader_parameter("cell", CELL)
	material_override = _mat
	visible = false


func _process(_delta: float) -> void:
	visible = cover > 0.03 and _has_field
	if _road == null:
		_find_road()
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _bake_at >= 0:
		_bake_step()
		return
	var fwd := -cam.global_basis.z
	var look_xz := Vector2(fwd.x, fwd.z)
	var shift := look_xz.normalized() * FORWARD_SHIFT_M if look_xz.length() > 0.05 else Vector2.ZERO
	var focus := Vector2(cam.global_position.x, cam.global_position.z) + shift
	var want := Vector2i((focus / CELL).floor()) - Vector2i(CELLS / 2, CELLS / 2)
	if not _has_field or (want - _origin).length() * CELL > RECENTER_M:
		_start_bake(want)


## New field at [param want]: columns that overlap the old one are copied,
## only the strips that moved in are baked (spread over frames).
func _start_bake(want: Vector2i) -> void:
	_pending_origin = want
	_baking = Image.create(CELLS, CELLS, false, Image.FORMAT_RF)
	_todo.clear()
	var shift := want - _origin
	if _has_field:
		_baking.blit_rect(_img, Rect2i(shift, Vector2i(CELLS, CELLS)), Vector2i.ZERO)
	for j: int in CELLS:
		for i: int in CELLS:
			var oi := i + shift.x
			var oj := j + shift.y
			if not _has_field or oi < 0 or oj < 0 or oi >= CELLS or oj >= CELLS:
				_todo.append(j * CELLS + i)
	_bake_at = 0


func _find_road() -> void:
	var life := get_tree().root.find_child("CityLife", true, false) as CityLife
	if life != null:
		_road = life.road


## Bakes the next columns; at the end the new field goes live at once.
func _bake_step() -> void:
	var stop := mini(_bake_at + BAKE_PER_FRAME, _todo.size())
	for n: int in range(_bake_at, stop):
		var k := _todo[n]
		var i := k % CELLS
		var j := k / CELLS
		var x := (_pending_origin.x + i + 0.5) * CELL
		var z := (_pending_origin.y + j + 0.5) * CELL
		var y := _road.height_at(x, z)
		if is_nan(y):
			y = _road.ground_at(x, z)
		_baking.set_pixel(i, j, Color(y, 0.0, 0.0))
	_bake_at = stop
	if _bake_at < _todo.size():
		return
	_bake_at = -1
	_img = _baking
	_tex.set_image(_img)
	_origin = _pending_origin
	_mat.set_shader_parameter("origin", Vector2(_origin) * CELL)
	_mat.set_shader_parameter("ready", true)
	_has_field = true


## One top quad and four side walls per column. UV = column (i, j);
## UV2.x = side (0 top, 1 -x, 2 +x, 3 -z, 4 +z), UV2.y = 1 on the upper edge.
## Vertex positions are in cells relative to the field; the shader places them.
static func _build_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	for j: int in CELLS:
		for i: int in CELLS:
			var c := Vector2(i, j)
			var x0 := float(i)
			var z0 := float(j)
			_quad(
				verts,
				uvs,
				uv2s,
				normals,
				idx,
				c,
				0.0,
				Vector3.UP,
				[
					Vector3(x0, 1, z0),
					Vector3(x0 + 1, 1, z0),
					Vector3(x0 + 1, 1, z0 + 1),
					Vector3(x0, 1, z0 + 1)
				]
			)
			_quad(
				verts,
				uvs,
				uv2s,
				normals,
				idx,
				c,
				1.0,
				Vector3.LEFT,
				[
					Vector3(x0, 1, z0 + 1),
					Vector3(x0, 1, z0),
					Vector3(x0, 0, z0),
					Vector3(x0, 0, z0 + 1)
				]
			)
			_quad(
				verts,
				uvs,
				uv2s,
				normals,
				idx,
				c,
				2.0,
				Vector3.RIGHT,
				[
					Vector3(x0 + 1, 1, z0),
					Vector3(x0 + 1, 1, z0 + 1),
					Vector3(x0 + 1, 0, z0 + 1),
					Vector3(x0 + 1, 0, z0)
				]
			)
			_quad(
				verts,
				uvs,
				uv2s,
				normals,
				idx,
				c,
				3.0,
				Vector3.FORWARD,
				[
					Vector3(x0, 1, z0),
					Vector3(x0 + 1, 1, z0),
					Vector3(x0 + 1, 0, z0),
					Vector3(x0, 0, z0)
				]
			)
			_quad(
				verts,
				uvs,
				uv2s,
				normals,
				idx,
				c,
				4.0,
				Vector3.BACK,
				[
					Vector3(x0 + 1, 1, z0 + 1),
					Vector3(x0, 1, z0 + 1),
					Vector3(x0, 0, z0 + 1),
					Vector3(x0 + 1, 0, z0 + 1)
				]
			)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _quad(
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array,
	normals: PackedVector3Array,
	idx: PackedInt32Array,
	cell: Vector2,
	side: float,
	n: Vector3,
	corners: Array
) -> void:
	var base := verts.size()
	for p: Vector3 in corners:
		verts.append(p)
		uvs.append(cell)
		uv2s.append(Vector2(side, p.y))
		normals.append(n)
	idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
