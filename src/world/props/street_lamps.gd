class_name StreetLamps
extends Node3D
## Alle Straßenlaternen der Stadt als Viertel-Batches plus ein Lichtbudget.
##
## Mast, Leuchtkopf und Bodenlichtfleck erscheinen als je ein
## [QuarterBatchNode] mit einem Batch je Viertelrechteck; die echten Lichter
## übernimmt ein [LightBudget]-Kind. Nur die kameranächsten Laternen leuchten
## wirklich, der Rest strahlt über Emission (Glow-Shader) und den additiven
## Bodenfleck.

## Glow-Shader für die Leuchtköpfe (Instanzfarbe x Energie).
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Additiver Shader für den Lichtfleck am Boden.
const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_glow.gdshader")
## Höhe des Mastes in Weltmetern.
const POLE_HEIGHT: float = 5.0
## Kantenlänge des Mastquerschnitts.
const POLE_WIDTH: float = 0.14
## Abmessungen des Leuchtkopfs.
const HEAD_SIZE := Vector3(0.45, 0.18, 0.45)
## Höhe des Leuchtkopfs über dem Mastfuß.
const HEAD_Y: float = 4.9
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
## Halbierung einer Maßzahl.
const HALF: float = 0.5
## Durchmesser-Vielfaches des Bodenflecks gegenüber dem Radius.
const DIAMETER_FACTOR: float = 2.0
## Leuchtköpfe blinken nie: Zyklus und Ein-Anteil bleiben auf Null.
const HEAD_CYCLE: float = 0.0
## Ein-Anteil für nicht blinkende Leuchtköpfe.
const HEAD_ON_TIME: float = 0.0
## Rauheit des Mastmaterials.
const POLE_ROUGHNESS: float = 0.8
## Leere Farbliste für Bauteile ohne Instanzfarben.
const EMPTY_COLORS: Array[Color] = []

## Das Lichtbudget der Laternen; die Zonen-Requisite melden ihre eigenen Quellen.
var budget: LightBudget = null
## Der Blockabstand der Karte für die Viertelrechtecke.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Alte Kinder fliegen raus, danach entstehen Mast, Köpfe, Bodenfleck
## und das [LightBudget] als neue Kinder.
func build(network: RoadNetwork) -> void:
	_spacing = network.config.block_spacing
	for child: Node in get_children():
		child.queue_free()
	var layout: LampLayout = LampLayout.build(network)
	add_child(_build_poles(layout))
	add_child(_build_heads(layout))
	add_child(_build_ground(layout))
	budget = LightBudget.new()
	budget.name = "LightBudget"
	add_child(budget)
	budget.setup(layout.positions, layout.colors)


## Stumpfes Material für die Masten; die Farbe kommt aus der Palette.
func _pole_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.CURB
	mat.roughness = POLE_ROUGHNESS
	return mat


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


## Mastkörper: eine Instanz je Laterne, Mitte auf halber Masthöhe.
func _build_poles(layout: LampLayout) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = Vector3(POLE_WIDTH, POLE_HEIGHT, POLE_WIDTH)
	var points: Array[Vector3] = []
	for p: Vector3 in layout.positions:
		points.append(p + Vector3.UP * POLE_HEIGHT * HALF)
	return _quarter("Poles", box, points, EMPTY_COLORS, _pole_material(), QuarterBatchNode.ROLE_MID)


## Leuchtkopf: eine Instanz je Laterne, Farbe ist die Lichtfarbe.
func _build_heads(layout: LampLayout) -> QuarterBatchNode:
	var box := BoxMesh.new()
	box.size = HEAD_SIZE
	var points: Array[Vector3] = []
	for p: Vector3 in layout.positions:
		points.append(p + Vector3.UP * HEAD_Y)
	return _quarter(
		"Heads", box, points, layout.colors, _head_material(), QuarterBatchNode.ROLE_GLOW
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
