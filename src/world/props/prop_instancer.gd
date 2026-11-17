class_name PropInstancer
extends RefCounted
## Baut die MultiMesh-Instanzen der Requisiten: eine Datei, viele Renderer.
##
## Alle Props-Renderer nutzen diese Helfer, damit keine Renderer-Kopier-code
## entsteht. Farben kommen aus [NeonPalette], nie aus einem Literal.

## Glow-Shader für blinkende und leuchtende Instanzen.
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Leere Farbliste für Bauteile ohne Instanzfarben.
const EMPTY_COLORS: Array[Color] = []
## Leere Datenliste für Bauteile ohne Instanzdaten.
const EMPTY_CUSTOMS: Array[Color] = []
## Halbierung einer Maßzahl.
const HALF: float = 0.5
## Rauheit stumpfer Materialien.
const DEFAULT_ROUGHNESS: float = 1.0


## Eine Instanz je Kasten: skalierte Einheits-Würfel in Weltkoordinaten.
static func boxes(
	node_name: String,
	boxes: Array[AABB],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	return mesh_instances(
		node_name, box, _centers(boxes), colors, material, customs, _scales(boxes)
	)


## Eine Instanz je Punkt auf einem fertigen Mesh.
static func points(
	node_name: String,
	mesh: Mesh,
	points: Array[Vector3],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	return mesh_instances(node_name, mesh, points, colors, material, customs)


## Eine Instanz je Punkt; [scales] indexgleich mit [points] oder leer.
static func mesh_instances(
	node_name: String,
	mesh: Mesh,
	points: Array[Vector3],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS,
	scales: Array[Vector3] = []
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = points.size()
	for i: int in points.size():
		mm.set_instance_transform(i, _transform(i, points, scales))
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst


## Transform einer Instanz: ohne Skala die Identität, sonst die Skala.
static func _transform(i: int, points: Array[Vector3], scales: Array[Vector3]) -> Transform3D:
	if scales.is_empty():
		return Transform3D(Basis.IDENTITY, points[i])
	return Transform3D(Basis.from_scale(scales[i]), points[i])


## Mittelpunkte einer Kastenliste.
static func _centers(boxes: Array[AABB]) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for b: AABB in boxes:
		points.append(b.get_center())
	return points


## Größen einer Kastenliste.
static func _scales(boxes: Array[AABB]) -> Array[Vector3]:
	var scales: Array[Vector3] = []
	for b: AABB in boxes:
		scales.append(b.size)
	return scales


## Viertel-Batch aus fertigen Transforms: ein MultiMesh je Viertelrechteck,
## ohne Material-Override (GLB-Meshes behalten ihre Oberflächenmaterialien).
static func quarter_transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	spacing: float,
	role: int
) -> QuarterBatchNode:
	return QuarterBatchNode.build(node_name, mesh, transforms, colors, customs, null, spacing, role)


## Fern-Batch (B16): grobe Viertel mit dem `_fern`-Mesh, sichtbar ab [begin_m].
static func far_transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	spacing: float,
	begin_m: float,
	role: int,
	end_override: float = 0.0
) -> FarBatchNode:
	return FarBatchNode.build(node_name, mesh, transforms, spacing, begin_m, role, end_override)


## Eine Instanz je fertigen Transform (Drehung und Größe inklusive).
static func transforms(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	material: Material,
	customs: Array[Color] = EMPTY_CUSTOMS
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst


## Kasten über einem Rechteck der xz-Ebene mit Unterkante [y].
static func box_on_rect(rect: Rect2, y: float, height: float) -> AABB:
	return AABB(
		Vector3(rect.position.x, y, rect.position.y), Vector3(rect.size.x, height, rect.size.y)
	)


## Rechteck, das nördlich der Uferlinie [shore] bleibt; südliche Kante wird
## abgeschnitten. Bleibt ein flaches Rechteck übrig, wenn es ganz südlich liegt.
static func rect_north(rect: Rect2, shore: float) -> Rect2:
	if rect.position.y >= shore:
		return rect
	if rect.end.y <= shore:
		return Rect2(Vector2(rect.position.x, shore), Vector2(rect.size.x, 0.0))
	return Rect2(Vector2(rect.position.x, shore), Vector2(rect.size.x, rect.end.y - shore))


## Zentrierter Kasten um einen Punkt in Weltkoordinaten.
static func box_centered(center: Vector3, size: Vector3) -> AABB:
	return AABB(center - size * HALF, size)


## Glow-Material: mit [cycle] 0 leuchtet es unverändert, sonst blinkt es.
static func glow_material(
	energy: float, cycle: float = 0.0, on_time: float = 0.0
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"cycle", cycle)
	mat.set_shader_parameter(&"on_time", on_time)
	return mat


## Sammel-Kiste: wachsende Listen aus Kasten und Farbe für eine gemeinsame Batch.
class BoxData:
	extends RefCounted
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []

	## Einen Kasten samt Farbe an die Listen anhängen.
	func append(box: AABB, color: Color) -> void:
		boxes.append(box)
		colors.append(color)


## Eine Batch aus gesammelten Kasten mit Instanzfarben.
static func box_batch(node_name: String, data: BoxData, material: Material) -> MultiMeshInstance3D:
	return boxes(node_name, data.boxes, data.colors, material)


## Stumpfes Material mit einer Farbe aus der Palette.
static func plain_material(
	color: Color, roughness: float = DEFAULT_ROUGHNESS
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat
