class_name QuarterBatchNode
extends Node3D
## Stadt-Batches je Viertel: ein [MultiMeshInstance3D] je Viertelrechteck aus 4 ×
## 4 Blockfächern. Die Sichtende jedes Viertels folgt der Sichtstufen-Tabelle
## (Abschnitt 4) aus [member Settings.view_distance]; ferne Viertel geben ganz
## auf. Leere Viertel entstehen nicht.

## Blockfächer je Viertelseite.
const CELLS: int = 4
## Blockabstand der Standardkarte in Metern; die Viertelbreite ist 4 × davon.
const DEFAULT_SPACING: float = 44.0
## Zeit bis zur neuen Sichtende in Sekunden.
const REFRESH: float = 0.5
## Blendstrecke am Sichtende in Metern.
const FADE_MARGIN: float = 60.0
## Leere Farbliste für Bauteile ohne Instanzfarbe.
const EMPTY_COLORS: Array[Color] = []
## Leere Datenliste für Bauteile ohne Instanzdaten.
const EMPTY_CUSTOMS: Array[Color] = []
## Rolle „alles” der Tabelle: Sichtende der Nah-Spalte.
const ROLE_NEAR: int = 0
## Rolle „nur Großes” der Tabelle: Sichtende der Mittel-Spalte.
const ROLE_MID: int = 1
## Rolle „nur Lichtpunkte” der Tabelle: Sichtende der Fern-Spalte.
const ROLE_GLOW: int = 2
## Sichtenden der Stufe NEAR (Abschnitt 4: 220, 500, 1000).
const END_NEAR := Vector3(220.0, 500.0, 1000.0)
## Sichtenden der Stufe MEDIUM (Abschnitt 4: 320, 800, 1600).
const END_MEDIUM := Vector3(320.0, 800.0, 1600.0)
## Sichtenden der Stufe FAR (Abschnitt 4: 420, 1200, 2600).
const END_FAR := Vector3(420.0, 1200.0, 2600.0)
## Die drei Reihen in Reihenfolge der [SettingsOptions.ViewDistance].
const END_ROWS: Array[Vector3] = [END_NEAR, END_MEDIUM, END_FAR]

## Rolle dieses Batches nach der Tabellen-Spalte.
var _role: int = ROLE_MID
## Zeit seit der letzten Neuberechnung der Sichtenden.
var _time: float = 0.0


## Baut einen Batch-Knoten aus [transforms]; [colors] und [customs] bleiben leer
## oder indexgleich mit [transforms]. [spacing] ist der Blockabstand der Karte,
## [role] wählt die Tabellen-Spalte der Sichtende.
static func build(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	customs: Array[Color],
	material: Material,
	spacing: float,
	role: int
) -> QuarterBatchNode:
	var node := QuarterBatchNode.new()
	node.name = node_name
	node._role = role
	var cell: float = spacing * CELLS
	var groups := _groups(transforms, spacing)
	var keys: Array = groups.keys()
	keys.sort()
	for key: Vector2i in keys:
		var indices: Array = groups[key]
		var inst := _quarter_mesh(mesh, indices, transforms, colors, customs, material, key, role)
		node.add_child(inst)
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
	key: Vector2i,
	role: int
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
	inst.visibility_range_end = _end_for(role)
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## Das Sichtende der Stufe zu [role]: Spalte der Reihe nach [Settings.view_distance].
static func _end_for(role: int) -> float:
	var row: Vector3 = END_ROWS[clampi(
		Settings.data.graphics.view_distance, 0, END_ROWS.size() - 1
	)]
	match role:
		ROLE_NEAR:
			return row.x
		ROLE_MID:
			return row.y
		_:
			return row.z


## Wirft den ganzen Batch keinen Schatten; für additive Bodenflecke.
func disable_shadows() -> void:
	for child: Node in get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Setzt alle 0,5 Sekunden die Sichtende je Viertel nach der Sichtstufe neu.
func _process(delta: float) -> void:
	_time += delta
	if _time < REFRESH:
		return
	_time = 0.0
	var end: float = _end_for(_role)
	for child: Node in get_children():
		(child as GeometryInstance3D).visibility_range_end = end
