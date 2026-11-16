class_name QuarterBatchNode
extends Node3D
## Stadt-Batches je Viertel: ein [MultiMeshInstance3D] je Viertelrechteck aus 4 ×
## 4 Blockfächern. Die Sichtende jedes Viertels wird alle [constant REFRESH]
## Sekunden aus der Kamera-Distanz gesetzt; ferne Viertel geben ganz auf.
## Leere Viertel entstehen nicht.

## Blockfächer je Viertelseite.
const CELLS: int = 4
## Blockabstand der Standardkarte in Metern; die Viertelbreite ist 4 × davon.
const DEFAULT_SPACING: float = 44.0
## Zeit bis zur neuen Sichtende in Sekunden.
const REFRESH: float = 0.5
## Sichtende für Gebäudekörper und Straßenbänder (Abschnitt 4: Mittel, Stufe NEAR).
const MID_MARGIN: float = 500.0
## Sichtende für Requisiten und Lichtköpfe (Abschnitt 4: Nah, Stufe NEAR).
const NEAR_MARGIN: float = 220.0
## Sichtende für Lichtpunkte und Glow-Requisiten (Abschnitt 4: Fern, Stufe NEAR).
const GLOW_MARGIN: float = 1000.0
## Blendstrecke am Sichtende in Metern.
const FADE_MARGIN: float = 60.0
## Sichtende ohne Kamera: alles bleibt sichtbar.
const NO_CAMERA_END: float = 100000.0
## Leere Farbliste für Bauteile ohne Instanzfarbe.
const EMPTY_COLORS: Array[Color] = []
## Leere Datenliste für Bauteile ohne Instanzdaten.
const EMPTY_CUSTOMS: Array[Color] = []

## Viertel-Mitte je Kind in Reihenfolge der Kinder.
var _centers: Array[Vector3] = []
## Zuschlag zur Kamera-Distanz für das Sichtende dieses Batches.
var _margin: float = MID_MARGIN
## Zeit seit der letzten Neuberechnung der Sichtenden.
var _time: float = 0.0


## Baut einen Batch-Knoten aus [transforms]; [colors] und [customs] bleiben leer
## oder indexgleich mit [transforms]. [spacing] ist der Blockabstand der Karte.
static func build(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	material: Material,
	spacing: float,
	margin: float
) -> QuarterBatchNode:
	var node := QuarterBatchNode.new()
	node.name = node_name
	node._margin = margin
	var cell: float = spacing * CELLS
	var groups := _groups(transforms, spacing)
	var keys: Array = groups.keys()
	keys.sort()
	for key: Vector2i in keys:
		var indices: Array = groups[key]
		var inst := _quarter_mesh(mesh, indices, transforms, colors, customs, material, key)
		node.add_child(inst)
		node._centers.append(Vector3((key.x + 0.5) * cell, 0.0, (key.y + 0.5) * cell))
	return node


## Die Indexlisten je Viertel über [transforms]; die Viertelmitte ist der Key.
static func _groups(transforms: Array[Transform3D], spacing: float) -> Dictionary:
	var result := Dictionary()
	var cell: float = spacing * CELLS
	for i: int in transforms.size():
		var origin: Vector3 = transforms[i].origin
		var key := Vector2i(int(floorf(origin.x / cell)), int(floorf(origin.z / cell)))
		if not result.has(key):
			result[key] = []
		result[key].append(i)
	return result


## Ein Batch für ein Viertel: die Instanzen der [indices] in Reihenfolge der Liste.
static func _quarter_mesh(
	mesh: Mesh,
	indices: Array,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	material: Material,
	key: Vector2i
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = mesh
	mm.instance_count = indices.size()
	for slot: int in indices.size():
		var i: int = indices[slot]
		mm.set_instance_transform(slot, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(slot, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(slot, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = "Quarter%d_%d" % [key.x, key.y]
	inst.multimesh = mm
	inst.material_override = material
	inst.visibility_range_end = NO_CAMERA_END
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## Wirft den ganzen Batch keinen Schatten; für additive Bodenflecke.
func disable_shadows() -> void:
	for child: Node in get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Die Kamera der Viewport oder null ohne Viewport.
func _camera() -> Camera3D:
	var vp: Viewport = get_viewport()
	return null if vp == null else vp.get_camera_3d()


## Setzt alle 0,5 Sekunden die Sichtende je Viertel auf Kamera-Distanz plus
## Zuschlag; ohne Kamera bleibt alles sichtbar.
func _process(delta: float) -> void:
	_time += delta
	if _time < REFRESH:
		return
	_time = 0.0
	var cam := _camera()
	if cam == null:
		return
	var origin: Vector3 = cam.global_position
	for i: int in get_child_count():
		var inst: MultiMeshInstance3D = get_child(i)
		inst.visibility_range_end = origin.distance_to(_centers[i]) + _margin
