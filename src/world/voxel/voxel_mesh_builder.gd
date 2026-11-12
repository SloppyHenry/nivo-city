class_name VoxelMeshBuilder
extends RefCounted
## Baut aus einem VoxelModel ein ArrayMesh: nur sichtbare Flächen, harte Normalen,
## Vertexfarben. Fläche 0 = matte Voxel, weitere Flächen = leuchtende, je Energie eine.

const EMISSIVE_SHADER: Shader = preload("res://assets/shaders/voxel_emissive.gdshader")
const ROUGHNESS: float = 0.9
const DIRECTIONS: Array[Vector3i] = [
	Vector3i.RIGHT,
	Vector3i.LEFT,
	Vector3i.UP,
	Vector3i.DOWN,
	Vector3i.BACK,
	Vector3i.FORWARD,
]
## Zwei Dreiecke je Quad, bezogen auf die erste Ecke.
const QUAD_INDICES: Array[int] = [0, 1, 2, 0, 2, 3]
## Ecken je Richtung im Einheitswürfel, von außen gesehen im Uhrzeigersinn.
const CORNERS: Dictionary = {
	Vector3i.RIGHT: [Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0)],
	Vector3i.LEFT: [Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1)],
	Vector3i.UP: [Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 1, 0)],
	Vector3i.DOWN: [Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],
	Vector3i.BACK: [Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1)],
	Vector3i.FORWARD: [Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0)],
}


## Sammelpuffer einer Surface. Als Klasse, damit die Packed-Arrays ohne Kopie wachsen.
class FaceBuffer:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()


static var _solid_material: StandardMaterial3D = null
static var _emissive_materials: Dictionary = {}


## Baut das Mesh; Flächen mit gleicher Energie kommen in eine eigene Surface.
static func build(model: VoxelModel) -> ArrayMesh:
	var groups: Dictionary = _collect_faces(model)
	var mesh := ArrayMesh.new()
	var keys: Array = groups.keys()
	# Sortiert aufsteigend: 0.0 (matte Flächen) kommt zuerst.
	keys.sort()
	for key: Variant in keys:
		_add_surface(mesh, groups[key], float(key))
	return mesh


## Sammelt alle sichtbaren Flächen, gruppiert nach Energie des Voxels.
static func _collect_faces(model: VoxelModel) -> Dictionary:
	var groups: Dictionary = {}
	for z: int in range(model.size.z):
		for y: int in range(model.size.y):
			for x: int in range(model.size.x):
				var pos := Vector3i(x, y, z)
				if not model.is_solid(pos):
					continue
				var index: int = model.get_voxel(pos)
				var energy: float = model.energy_of(index)
				if not groups.has(energy):
					groups[energy] = FaceBuffer.new()
				for dir: Vector3i in DIRECTIONS:
					if not model.is_solid(pos + dir):
						_add_face(groups[energy], pos, dir, model.color_of(index), model)
	return groups


## Hängt eine Quad-Fläche an den Puffer an (Offset: Pivot unten mittig).
static func _add_face(
	buffer: FaceBuffer, pos: Vector3i, dir: Vector3i, color: Color, model: VoxelModel
) -> void:
	var offset := Vector3(-model.size.x * 0.5, 0.0, -model.size.z * 0.5) * model.voxel_size
	var base: int = buffer.verts.size()
	for corner: Vector3 in CORNERS[dir]:
		buffer.verts.append((Vector3(pos) + corner) * model.voxel_size + offset)
		buffer.normals.append(Vector3(dir))
		buffer.colors.append(color)
	for step: int in QUAD_INDICES:
		buffer.indices.append(base + step)


## Setzt eine Surface aus dem Puffer zusammen und weist ihr das Material zu.
static func _add_surface(mesh: ArrayMesh, buffer: FaceBuffer, energy: float) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buffer.verts
	arrays[Mesh.ARRAY_NORMAL] = buffer.normals
	arrays[Mesh.ARRAY_COLOR] = buffer.colors
	arrays[Mesh.ARRAY_INDEX] = buffer.indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface: int = mesh.get_surface_count() - 1
	if energy > 0.0:
		mesh.surface_set_material(surface, _emissive_mat(energy))
	else:
		mesh.surface_set_material(surface, _solid_mat())


## Anzahl sichtbarer Flächen – ohne Mesh, nur zur Kontrolle.
static func count_visible_faces(model: VoxelModel) -> int:
	var count: int = 0
	for z: int in range(model.size.z):
		for y: int in range(model.size.y):
			for x: int in range(model.size.x):
				var pos := Vector3i(x, y, z)
				if not model.is_solid(pos):
					continue
				for dir: Vector3i in DIRECTIONS:
					if not model.is_solid(pos + dir):
						count += 1
	return count


## Standardmaterial für matte Voxel (Vertexfarben als Albedo).
static func _solid_mat() -> StandardMaterial3D:
	if _solid_material == null:
		_solid_material = StandardMaterial3D.new()
		_solid_material.vertex_color_use_as_albedo = true
		_solid_material.vertex_color_is_srgb = true
		_solid_material.roughness = ROUGHNESS
	return _solid_material


## ShaderMaterial pro Energie – wird einmal erzeugt und wiederverwendet.
static func _emissive_mat(energy: float) -> ShaderMaterial:
	if not _emissive_materials.has(energy):
		var mat := ShaderMaterial.new()
		mat.shader = EMISSIVE_SHADER
		mat.set_shader_parameter("energy", energy)
		_emissive_materials[energy] = mat
	return _emissive_materials[energy] as ShaderMaterial
