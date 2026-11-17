class_name FarBatchNode
extends Node3D
## Fern-Batches je grobem Viertel: ein [MultiMeshInstance3D] mit dem groben
## `_fern`-Mesh (B16), sichtbar ab [begin_m] bis zur Sichtweite der Rolle.
## Grobe Viertel (8 × 8 Blockfächer), damit die Fern-Stufe wenige Draw Calls
## kostet. Weiches Einblenden ab [begin_m], kein Aufploppen (E1 T3.2).

## Blockfächer je Viertelseite.
const CELLS: int = 8
## Zeit bis zur neuen Sichtende in Sekunden.
const REFRESH: float = 0.5
## Blendstrecke an beiden Grenzen in Metern.
const FADE_MARGIN: float = 12.0
## Leere Farbliste für Bauteile ohne Instanzfarbe.
const EMPTY_COLORS: Array[Color] = []
## Leere Datenliste für Bauteile ohne Instanzdaten.
const EMPTY_CUSTOMS: Array[Color] = []

## Ab dieser Entfernung ist der Batch sichtbar (lod_json.fern_ab_m).
var begin_m: float = 20.0
## Rolle nach der Tabellen-Spalte (wie QuarterBatchNode).
var _role: int = QuarterBatchNode.ROLE_MID
## Sichtende-Override (0 = Tabellenwert der Rolle); kappen z. B. Kleinkram.
var end_override: float = 0.0
## Zeit seit der letzten Neuberechnung der Sichtenden.
var _time: float = 0.0
## Mikrosekunden des letzten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_last: int = 0
## Mikrosekunden des längsten Bau-Schritts in _process (nur Profilieren, T0.3).
var build_usec_max: int = 0


## Baut einen Fern-Batch aus [transforms] mit dem groben [mesh].
static func build(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	spacing: float,
	begin_m: float,
	role: int,
	end_override: float = 0.0
) -> FarBatchNode:
	var node := FarBatchNode.new()
	node.name = node_name
	node.begin_m = begin_m
	node._role = role
	node.end_override = end_override
	var cell: float = spacing * CELLS
	var groups := _groups(transforms, cell)
	var keys: Array = groups.keys()
	keys.sort()
	for key: Vector2i in keys:
		node.add_child(_quarter_mesh(mesh, groups[key], transforms, key, node))
	return node


## Die Indexlisten je grobem Viertel über [transforms]; die Viertelmitte ist der Key.
static func _groups(transforms: Array[Transform3D], cell: float) -> Dictionary:
	var result := Dictionary()
	for i: int in transforms.size():
		var origin: Vector3 = transforms[i].origin
		var key := Vector2i(int(floorf(origin.x / cell)), int(floorf(origin.z / cell)))
		if not result.has(key):
			result[key] = []
		result[key].append(i)
	return result


## Ein MultiMeshInstance3D für ein grobes Viertel: sichtbar ab [begin_m].
static func _quarter_mesh(
	mesh: Mesh, indices: Array, transforms: Array[Transform3D], key: Vector2i, node: FarBatchNode
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = indices.size()
	for slot: int in indices.size():
		mm.set_instance_transform(slot, transforms[indices[slot]])
	var inst := MultiMeshInstance3D.new()
	inst.name = "Far%d_%d" % [key.x, key.y]
	inst.multimesh = mm
	inst.visibility_range_begin = node.begin_m
	inst.visibility_range_begin_margin = FADE_MARGIN
	inst.visibility_range_end = end_for(node._role, node.end_override)
	inst.visibility_range_end_margin = FADE_MARGIN
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return inst


## Das Sichtende der eingestellten Sichtstufe, ggf. gekappt auf [end_override].
static func end_for(role: int, end_override: float) -> float:
	var end := ViewRanges.end(Settings.data.graphics.view_distance, role)
	if end_override > 0.0:
		end = minf(end, end_override)
	return end


## Das Sichtende dieses Batches.
func _end_for() -> float:
	return end_for(_role, end_override)


## Wirft den ganzen Fern-Batch keinen Schatten (grobe Stufe, E1 T3.1/T3.2).
func disable_shadows() -> void:
	for child: Node in get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Setzt alle 0,5 Sekunden die Sichtenden je Viertel nach der Sichtstufe neu.
func _process(delta: float) -> void:
	_time += delta
	if _time < REFRESH:
		return
	_time = 0.0
	var t0 := Time.get_ticks_usec()
	var end: float = _end_for()
	for child: Node in get_children():
		(child as GeometryInstance3D).visibility_range_end = end
	_record_build(Time.get_ticks_usec() - t0)


## Merkt [usec] als letzten und ggf. längsten Bau-Schritt.
func _record_build(usec: int) -> void:
	build_usec_last = usec
	build_usec_max = maxi(build_usec_max, usec)
