class_name StreetLamps
extends Node3D
## Alle Straßenlaternen der Stadt als Viertel-Batches plus ein Lichtbudget.
##
## Die Masten sind GLB-MultiMeshes je Laternenart (A1.2, StreetLampAssets:
## strassenlaterne/doppellaterne/laterne_alt), der Ausleger zeigt zur
## Fahrbahn. Leuchtköpfe und Bodenlichtfleck bleiben Glow-Batches; die
## Lichtpunkte sitzen an den GLB-extras (lichthoehe_m/ausleger_m), die
## echten Lichter übernimmt ein [LightBudget]-Kind mit je Quelle eigener Höhe.

## Bis hierher (m) zeigt der Mast sein GLB-Modell, dahinter einen Stab.
const POLE_DETAIL_END := 140.0
## Kantenlänge des Fern-Stabs (m).
const POLE_STICK_WIDTH := 0.2
## Glow-Shader für die Leuchtköpfe (Instanzfarbe x Energie).
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Additiver Shader für den Lichtfleck am Boden.
const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_glow.gdshader")
## Abmessungen des Leuchtkopfs.
const HEAD_SIZE := Vector3(0.45, 0.18, 0.45)
## Leuchtstärke des Leuchtkopfs: das Mockup leuchtet × 3,2, aber seine Werte
## schneiden zu weiß ab. Godots Tonemap drückt sie; 7,5 erscheint wie im
## Mockup weiß und sein Glow greift auch auf 260 m als Lichtpunkt (E3).
const HEAD_ENERGY: float = 7.5
## Radius des Lichtflecks am Boden wie im Mockup: r = 3.
const GROUND_RADIUS: float = 3.0
## Lage des Bodenflecks: knapp über dem Gehweg (Bordsteinhöhe 0.18).
const GROUND_Y: float = 0.2
## Deckkraft des additiven Bodenflecks: das Mockup nutzt 0,42; mehrere Flecke
## überlagern sich in Kameranahe, darum 0,22 statt 0,6 (Fehlerliste 11.C, E1).
const GROUND_OPACITY: float = 0.22
## Durchmesser-Vielfaches des Bodenflecks gegenüber dem Radius.
const DIAMETER_FACTOR: float = 2.0
## Leuchtköpfe blinken nie: Zyklus und Ein-Anteil bleiben auf Null.
const HEAD_CYCLE: float = 0.0
## Ein-Anteil für nicht blinkende Leuchtköpfe.
const HEAD_ON_TIME: float = 0.0
## Leere Farbliste für Bauteile ohne Instanzfarben.
const EMPTY_COLORS: Array[Color] = []

## Das Lichtbudget der Laternen; die Zonen-Requisite melden ihre eigenen Quellen.
var budget: LightBudget = null
## Das Laternen-Layout des letzten Aufbaus (A1.3: Abstand der Möbel zu Laternen).
var layout: LampLayout = null
## Der Blockabstand der Karte für die Viertelrechtecke.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Baut Masten, Köpfe, Bodenfleck und Lichtbudget aus einem fertigen Layout
## (neue Stadt: [GraphLampLayout]); [spacing] = Kantenlänge der Viertel-Batches.
func build_layout(layout: LampLayout, spacing: float = QuarterBatchNode.DEFAULT_SPACING) -> void:
	_spacing = spacing
	for child: Node in get_children():
		child.queue_free()
	self.layout = layout
	add_child(_build_poles(layout))
	add_child(_build_heads(layout))
	add_child(_build_ground(layout))
	budget = LightBudget.new()
	budget.name = "LightBudget"
	add_child(budget)
	var sources: Dictionary = _light_sources(layout)
	budget.setup(sources.points, sources.colors, sources.heights)


## Glow-ShaderMaterial für die Leuchtköpfe; ohne Blinken.
func _head_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", HEAD_ENERGY)
	mat.set_shader_parameter(&"cycle", HEAD_CYCLE)
	mat.set_shader_parameter(&"on_time", HEAD_ON_TIME)
	return mat


## ShaderMaterial für den additiven Lichtfleck am Boden.
func _ground_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter(&"opacity", GROUND_OPACITY)
	return mat


## Schlichter Stab in Masthöhe für die Ferne: der GLB-Mast hat Hunderte Dreiecke,
## ab [constant POLE_DETAIL_END] sind davon nur ein, zwei Pixel zu sehen.
static func _pole_stick(mesh: Mesh) -> Mesh:
	var top := mesh.get_aabb().end.y
	var box := BoxMesh.new()
	box.size = Vector3(POLE_STICK_WIDTH, top, POLE_STICK_WIDTH)
	var st := SurfaceTool.new()
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, top * 0.5, 0.0)))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL_DARK
	st.set_material(mat)
	return st.commit()


## GLB-Masten: je Laternenart ein Viertel-Batch mit dem GLB-Mast-Mesh.
func _build_poles(layout: LampLayout) -> Node3D:
	var parent := Node3D.new()
	parent.name = "Poles"
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var mesh := StreetLampAssets.housing_mesh(kind)
		var transforms: Array[Transform3D] = []
		for i: int in layout.count():
			if layout.kinds[i] == kind:
				transforms.append(
					StreetLampAssets.glb_placement(layout.positions[i], layout.facings[i])
				)
		if transforms.is_empty():
			continue
		parent.add_child(
			QuarterBatchNode.build(
				"Poles%d" % kind,
				mesh,
				transforms,
				EMPTY_COLORS,
				QuarterBatchNode.EMPTY_CUSTOMS,
				null,
				_spacing,
				QuarterBatchNode.ROLE_NEAR
			)
		)
		var near := parent.get_child(-1) as QuarterBatchNode
		near.end_override = POLE_DETAIL_END
		var stick := _pole_stick(mesh)
		parent.add_child(
			FarBatchNode.build(
				"PoleSticks%d" % kind,
				stick,
				transforms,
				_spacing,
				POLE_DETAIL_END,
				QuarterBatchNode.ROLE_NEAR
			)
		)
	return parent


## Leuchtköpfe: eine Instanz je Lichtpunkt (GLB-extras je Laternenart).
func _build_heads(layout: LampLayout) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = HEAD_SIZE
	var sources: Dictionary = _light_sources(layout)
	var points: Array[Vector3] = []
	for i: int in sources.points.size():
		points.append(sources.points[i] + Vector3.UP * sources.heights[i])
	return _quarter(
		"Heads", box, points, sources.colors, _head_material(), QuarterBatchNode.ROLE_GLOW
	)


## Lichtfleck am Boden: eine Instanz je Laterne, wirft keinen Schatten.
func _build_ground(layout: LampLayout) -> QuarterBatchNode:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * GROUND_RADIUS * DIAMETER_FACTOR
	var points: Array[Vector3] = []
	for p: Vector3 in layout.positions:
		points.append(p + Vector3.UP * GROUND_Y)
	var node := _quarter(
		"GroundGlow", plane, points, layout.colors, _ground_material(), QuarterBatchNode.ROLE_GLOW
	)
	node.disable_shadows()
	return node


## Lichtpunkte aller Laternen: Weltposition (y = 0), Farbe und Höhe je
## Punkt — die Höhe kommt aus den GLB-extras der Laternenart (A1.2).
func _light_sources(layout: LampLayout) -> Dictionary:
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	var heights: Array[float] = []
	for i: int in layout.count():
		var placement := StreetLampAssets.glb_placement(layout.positions[i], layout.facings[i])
		for offset: Vector3 in StreetLampAssets.light_offsets(layout.kinds[i]):
			var w: Vector3 = placement * offset
			points.append(Vector3(w.x, 0.0, w.z))
			heights.append(w.y)
			colors.append(layout.colors[i])
	return {"points": points, "colors": colors, "heights": heights}


## Ein Viertel-Batch aus gleichen Meshen: je Punkt eine Instanz.
## [colors] leer = keine Instanzfarben, sonst indexgleich mit [points].
func _quarter(
	node_name: String,
	mesh: Mesh,
	points: Array[Vector3],
	colors: Array[Color],
	material: Material,
	margin: float
) -> QuarterBatchNode:
	var transforms: Array[Transform3D] = []
	for p: Vector3 in points:
		transforms.append(Transform3D(Basis.IDENTITY, p))
	return QuarterBatchNode.build(
		node_name,
		mesh,
		transforms,
		colors,
		QuarterBatchNode.EMPTY_CUSTOMS,
		material,
		_spacing,
		margin
	)
