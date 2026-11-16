class_name RoadBuilder
extends Node3D
## Baut aus einem [RoadNetwork] die sichtbare Straße: Asphalt, erhöhte
## Gehwegplatten mit Fliesen, Bordsteine und Fahrbahnmarkierungen.
## Wiederholte Platten laufen als MultiMesh, die Markierungen als Viertel-Batches
## aus [QuarterBatchNode]. Gehweg und Bordstein entstehen nur dort, wo das
## Netz Gehwegplatten liefert; die Mittellinien werden wie geliefert gezeichnet
## (gestrichelt auf dem Land).

const CURB_WIDTH: float = 0.18
## Der Bordstein ragt diese Menge über den Gehweg hinaus.
const CURB_EXTRA: float = 0.02
const MARKING_HEIGHT: float = 0.01
const MARKING_Y: float = 0.006
## Leuchtstärke weißer Markierungen: Das Mockup nutzt Weiß × 0,55, aber seine
## Tonemap schneidet die Linie zu weiß ab. Godots ACES drückt sie, darum 0,75.
const WHITE_ENERGY: float = 0.75
## Leuchtstärke gelber Markierungen: Das Mockup nutzt Gelb × 0,7, aber seine
## Tonemap schneidet die Linien zu weiß ab. Godots ACES drückt sie, darum 0,9.
const YELLOW_ENERGY: float = 0.9
## Leuchtstärke der Überwegstreifen: Das Mockup nutzt dasselbe Weiß wie die
## Randlinien, dort schneidet es die Fläche zu weiß ab. Godots Tonemap macht
## die großen Streifen zu hell – die Kreuzung leuchtet über den Zielwert.
const ZEBRA_ENERGY: float = 0.55

## Der Blockabstand der Karte für die Viertelrechtecke der Markierungen.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Erzeugt die komplette Straßengruppe; [rng] sorgt für den Asphalt-Sprenkel.
func build(network: RoadNetwork, rng: RandomNumberGenerator) -> void:
	_spacing = network.config.block_spacing
	for child: Node in get_children():
		child.queue_free()
	_build_asphalt(network, rng)
	_build_sidewalks(network)
	_build_curbs(network)
	_build_markings(network)


## Durchgehende Asphaltfläche über den gesamten Stadtgrund; der Sürand
## bleibt frei, damit das Flussband darunter sichtbar bleibt.
func _build_asphalt(network: RoadNetwork, rng: RandomNumberGenerator) -> void:
	var shore: float = WaterPlanner.river_shore(network.half_extent())
	var plane := PlaneMesh.new()
	plane.size = Vector2(network.half_extent() * 2.0, network.half_extent() - shore)
	var inst := MeshInstance3D.new()
	inst.name = "Asphalt"
	inst.mesh = plane
	inst.transform.origin = Vector3(0.0, 0.0, shore + (network.half_extent() - shore) * 0.5)
	inst.material_override = RoadTextures.asphalt_material(rng)
	add_child(inst)


## Erhöhte Gehwegplatten: eine Platte je Blockfach.
func _build_sidewalks(network: RoadNetwork) -> void:
	var h: float = network.config.curb_height
	add_child(_boxes("Sidewalks", network.sidewalk_slabs, h, h * 0.5, RoadTextures.tile_material()))


## Bordsteinkanten innen an jedem Plattenrand.
func _build_curbs(network: RoadNetwork) -> void:
	var rects: Array[Rect2] = []
	for slab: Rect2 in network.sidewalk_slabs:
		rects.append(Rect2(slab.position, Vector2(slab.size.x, CURB_WIDTH)))
		rects.append(
			Rect2(
				Vector2(slab.position.x, slab.end.y - CURB_WIDTH), Vector2(slab.size.x, CURB_WIDTH)
			)
		)
		rects.append(Rect2(slab.position, Vector2(CURB_WIDTH, slab.size.y)))
		rects.append(
			Rect2(
				Vector2(slab.end.x - CURB_WIDTH, slab.position.y), Vector2(CURB_WIDTH, slab.size.y)
			)
		)
	var h: float = network.config.curb_height + CURB_EXTRA
	add_child(
		_boxes("Curbs", rects, h, h * 0.5, RoadTextures.flat_material(NeonPalette.CURB, false))
	)


## Fahrbahnmarkierungen: Weiß für Rand- und Haltlinien, die Streifen der
## Überwege leuchten schwächer. Je Batch ein Kind pro Viertelrechteck.
func _build_markings(network: RoadNetwork) -> void:
	var white: Array[Rect2] = []
	white.append_array(network.edge_lines)
	white.append_array(network.stop_lines)
	var yellow: Array[Rect2] = []
	yellow.append_array(network.center_lines)
	add_child(
		_marking_batch(
			"WhiteMarkings", white, NeonPalette.flat(NeonPalette.MARKING_WHITE, WHITE_ENERGY)
		)
	)
	add_child(
		_marking_batch(
			"YellowMarkings", yellow, NeonPalette.flat(NeonPalette.MARKING_YELLOW, YELLOW_ENERGY)
		)
	)
	add_child(
		_marking_batch(
			"CrosswalkStripes",
			network.zebra_stripes,
			NeonPalette.flat(NeonPalette.MARKING_WHITE, ZEBRA_ENERGY)
		)
	)


## Ein Viertel-Batch der Markierungen; die Farbe ist fertig aus [color].
func _marking_batch(node_name: String, rects: Array[Rect2], color: Color) -> QuarterBatchNode:
	var transforms: Array[Transform3D] = []
	for r: Rect2 in rects:
		var c: Vector2 = r.get_center()
		var basis := Basis.from_scale(Vector3(r.size.x, MARKING_HEIGHT, r.size.y))
		transforms.append(Transform3D(basis, Vector3(c.x, MARKING_Y, c.y)))
	var material := RoadTextures.flat_material(color, true)
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	return QuarterBatchNode.build(
		node_name,
		unit,
		transforms,
		QuarterBatchNode.EMPTY_COLORS,
		QuarterBatchNode.EMPTY_CUSTOMS,
		material,
		_spacing,
		QuarterBatchNode.MID_MARGIN
	)


## Ein MultiMesh aus skalierten Einheits-Würfeln, je Rechteck eine Instanz.
func _boxes(
	node_name: String, rects: Array[Rect2], height: float, center_y: float, material: Material
) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = rects.size()
	for i: int in rects.size():
		var r: Rect2 = rects[i]
		var c: Vector2 = r.get_center()
		var basis := Basis.from_scale(Vector3(r.size.x, height, r.size.y))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(c.x, center_y, c.y)))
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst
