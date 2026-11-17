class_name QuarterBatchNode
extends Node3D
## Stadt-Batches je Viertel: ein [MultiMeshInstance3D] je Viertelrechteck aus 4 ×
## 4 Blockfächern. Die Sichtende jedes Viertels folgt der Sichtstufen-Tabelle
## von [method ViewRanges.end]; ferne Viertel geben ganz auf. Leere Viertel
## entstehen nicht.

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
## Rolle „Nah (alles)” der Tabelle: Spalte 0 von [method ViewRanges.end].
const ROLE_NEAR: int = 0
## Rolle „Mittel (nur Großes)” der Tabelle: Spalte 1.
const ROLE_MID: int = 1
## Rolle „Fern (nur Lichtpunkte)” der Tabelle: Spalte 2.
const ROLE_GLOW: int = 2

## Rolle dieses Batches nach der Tabellen-Spalte.
var _role: int = ROLE_MID
## Sichtende-Override (0 = Tabellenwert der Rolle); kapppt z. B. Kleinkram
## auf 30 m oder den Nah-Baum auf seine fern_ab_m (E1 T3.2/T3.3).
var end_override: float = 0.0
## Blendstrecke am Sichtende in Metern.
var fade_margin: float = FADE_MARGIN
## Zeit seit der letzten Neuberechnung der Sichtenden.
var _time: float = 0.0
## Mikrosekunden des letzten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_last: int = 0
## Mikrosekunden des längsten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_max: int = 0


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
	inst.visibility_range_end = end_for(role, 0.0)
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## Das Sichtende der eingestellten Sichtstufe zu [role], gekappt auf
## [end_override] (> 0); statisch für den Bau, instanziiert mit Membern.
static func end_for(role: int, end_override: float) -> float:
	var end := ViewRanges.end(Settings.data.graphics.view_distance, role)
	if end_override > 0.0:
		end = minf(end, end_override)
	return end


## Das Sichtende dieses Batches.
func _end_for(role: int) -> float:
	return end_for(role, end_override)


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
	var t0 := Time.get_ticks_usec()
	var end: float = _end_for(_role)
	for child: Node in get_children():
		var gi := child as GeometryInstance3D
		gi.visibility_range_end = end
		gi.visibility_range_end_margin = fade_margin
	_record_build(Time.get_ticks_usec() - t0)


## Merkt [usec] als letzten und ggf. längsten Bau-Schritt.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)
