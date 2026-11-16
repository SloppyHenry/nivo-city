class_name WaterSurfaces
extends Node3D
## Rendert die Gewässer der großen Karte (W1.4): ein Mesh je Gruppe (Flüsse,
## Ufer, Seen, Kühlsee, Schleierfall) plus eine Gischt-Batch am Fuß des Falls.
## Das Wasser nutzt den vorhandenen Glow-Shader der Stadt (water_glow).

const WATER_SHADER: Shader = preload("res://assets/shaders/water_glow.gdshader")
const RIVER_ENERGY := 2.2
const LAKE_ENERGY := 2.4
const TOXIC_ENERGY := 3.4
const FALL_ENERGY := 4.2
const FOAM_ENERGY := 3.0
const SPARK_STRENGTH := 1.2

var _data: WorldMapData = null
var _field: HeightField = null


## Beim Start: Weltkarte und Höhenfeld laden, dann alle Wasser-Meshes bauen.
func _ready() -> void:
	if _data != null:
		return
	var data := WorldMapData.load_file()
	var field := HeightField.load_file()
	if data == null or field == null:
		push_error("Wasser braucht Weltkarte und Höhenfeld.")
		return
	setup(data, field)


## Plant mit WaterPlannerRegion und hängt die Meshes ein.
func setup(data: WorldMapData, field: HeightField) -> void:
	_data = data
	_field = field
	var plan := WaterPlannerRegion.plan(data, field)
	_add_mesh("Rivers", plan.water, _water_material(RIVER_ENERGY, NeonPalette.WATER_SPARK))
	_add_mesh("Banks", plan.banks, _bank_material())
	_add_mesh("Lakes", plan.lakes, _water_material(LAKE_ENERGY, NeonPalette.WATER_SPARK))
	_add_mesh("ToxicLake", plan.toxic, _water_material(TOXIC_ENERGY, NeonPalette.WATER_TOXIC))
	_add_mesh("Fall", plan.fall, _water_material(FALL_ENERGY, NeonPalette.WATER_FALL))
	_add_foam(plan.foam)


## Ein Mesh aus einer geplanten Fläche; leere Flächen bleiben weg.
func _add_mesh(node_name: String, surface: WaterPlannerRegion.Surface, material: Material) -> void:
	if surface.verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surface.verts
	arrays[Mesh.ARRAY_NORMAL] = surface.normals
	arrays[Mesh.ARRAY_COLOR] = surface.colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	add_child(inst)


## Die Gischt-Kisten als eine MultiMesh-Batch mit Glow-Material.
func _add_foam(boxes: Array[AABB]) -> void:
	if boxes.is_empty():
		return
	var data := PropInstancer.BoxData.new()
	for box: AABB in boxes:
		data.append(box, NeonPalette.WATER_FOAM)
	add_child(PropInstancer.box_batch("Foam", data, PropInstancer.glow_material(FOAM_ENERGY)))


## Glow-Material des Wassers: Grundfarbe x Energie mit wandernden Glanzlinien.
static func _water_material(energy: float, spark: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"spark_color", spark)
	mat.set_shader_parameter(&"spark_strength", SPARK_STRENGTH)
	return mat


## Stumpfes Material der Uferstreifen mit Vertexfarben.
static func _bank_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	return mat
