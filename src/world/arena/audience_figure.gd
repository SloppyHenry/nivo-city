class_name AudienceFigure
extends RefCounted
## The simple figure for people in the audience beyond the first few meters: a handful of
## boxes, colored and moved by its shader. UV.x tells the shader which part a vertex belongs
## to, UV.y how far along an arm it is.

enum Part { LEGS, BODY, HEAD, ARM_LEFT, ARM_RIGHT }

const SHADER := preload("res://src/world/arena/audience_figure.gdshader")
## Colors of hair and faces in the shader.
const LOOKS := 5
## Middle and size of the boxes (m); the figure looks to -z.
const BOXES: Array[Array] = [
	[Part.LEGS, Vector3(-0.09, 0.4, 0.0), Vector3(0.14, 0.8, 0.17)],
	[Part.LEGS, Vector3(0.09, 0.4, 0.0), Vector3(0.14, 0.8, 0.17)],
	[Part.BODY, Vector3(0.0, 1.06, 0.0), Vector3(0.4, 0.54, 0.22)],
	[Part.HEAD, Vector3(0.0, 1.52, 0.0), Vector3(0.32, 0.3, 0.28)],
	[Part.ARM_LEFT, Vector3(-0.26, 1.05, 0.0), Vector3(0.1, 0.52, 0.12)],
	[Part.ARM_RIGHT, Vector3(0.26, 1.05, 0.0), Vector3(0.1, 0.52, 0.12)],
]

static var _mesh: ArrayMesh


static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in BOXES:
		_add_box(st, b[0], b[1], b[2])
	_mesh = st.commit()
	return _mesh


static func material() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SHADER
	out.set_shader_parameter(&"legs", NeonPalette.METAL_DARK)
	out.set_shader_parameter(&"hair", PackedColorArray(NeonPalette.HAIR_COLORS.slice(0, LOOKS)))
	out.set_shader_parameter(&"face", PackedColorArray(NeonPalette.NEON_COLORS.slice(0, LOOKS)))
	return out


static func _add_box(st: SurfaceTool, part: Part, mid: Vector3, size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	var arrays := box.get_mesh_arrays()
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_normal(normals[i])
		st.set_uv(Vector2(float(part), 0.5 - at[i].y / size.y))
		st.add_vertex(mid + at[i])
