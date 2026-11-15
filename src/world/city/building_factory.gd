class_name BuildingFactory
extends Node3D
## Baut aus [BuildingSpec]s die sichtbaren Hochhäuser.
##
## Alle Bauteile laufen als wenige MultiMeshes aus skalierten Einheits-Würfeln:
## eine Instanz je Kasten. Fassade, Dachrequisiten, Maste, Blinklichter und
## Neonkanten teilen sich so auf fünf [MultiMeshInstance3D] auf.

## Fassaden-Shader mit prozeduralen Fenstern.
const FACADE_SHADER: Shader = preload("res://assets/shaders/building_facade.gdshader")
## Glow-Shader für Neonkanten und Blinklichter.
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")

## Schlanker Antennenmast in Weltmetern.
const MAST_SIZE := Vector3(0.12, 4.0, 0.12)
## Kantenlänge des Blinklichts.
const BEACON_SIZE: float = 0.3
## Leuchtstärke des Blinklichts.
const BEACON_ENERGY: float = 3.2
## Dauer eines Blinkzyklus in Sekunden.
const BEACON_CYCLE: float = 1.6
## Anteil der Zykluszeit, in der das Licht brennt.
const BEACON_ON: float = 0.25
## Dicke einer Neonleiste.
const NEON_THICKNESS: float = 0.12
## Leuchtstärke der Neonkante: Godots Glow greift schwächer und seine Tonemap
## drückt die Werte, darum 3,6 statt der Mockup-Stärke 2,2.
const NEON_ENERGY: float = 3.6
## Leuchtstärke der Fenster wie im Mockup: 1,25.
const WINDOW_ENERGY: float = 1.25
## Neonkanten blinken nie: Zyklus und Ein-Anteil bleiben auf Null.
const NEON_STATIC_CYCLE: float = 0.0
## Ein-Anteil für nicht blinkende Neonkanten.
const NEON_STATIC_ON: float = 0.0
## Halbierung einer Kantenlänge.
const HALF: float = 0.5
## Vier Leisten je Neonkante.
const NEON_BAR_COUNT: int = 4
## Anteil der Körnerhöhe am L-fluegel.
const WING_HEIGHT: float = 0.75
## Grundmaß der Turmspitze in x und z.
const SPIRE_SIZE := Vector2(0.5, 0.5)


## Alte Kinder fliegen raus, danach entstehen Fassaden, Dachrequisiten,
## Antennenmaste, Blinklichter und Neonkanten als neue Kinder.
func build(specs: Array[BuildingSpec]) -> void:
	for child: Node in get_children():
		child.queue_free()
	add_child(_build_facades(specs))
	add_child(_build_props(specs))
	add_child(_build_roofs(specs))
	add_child(_build_masts(specs))
	add_child(_build_spires(specs))
	add_child(_build_beacons(specs))
	add_child(_build_neon(specs))


## Turmspitzen aller Specs: ein schlanker Kasten je Spitze, mittig auf der
## obersten Fläche, Unterkante = Dachoberkante.
func _build_spires(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	for spec: BuildingSpec in specs:
		if spec.has_spire:
			var c: Vector2 = spec.top_rect().get_center()
			var y: float = spec.top_height()
			var base := Vector3(c.x - SPIRE_SIZE.x * HALF, y, c.y - SPIRE_SIZE.y * HALF)
			boxes.append(AABB(base, Vector3(SPIRE_SIZE.x, spec.spire_height, SPIRE_SIZE.y)))
	return _multimesh("Spires", boxes, [], [], _prop_material())


## Sattdächer aller Specs: ein Knoten mit zwei Batches je First-Richtung.
func _build_roofs(specs: Array[BuildingSpec]) -> Node3D:
	return RoofBuilder.build(specs)


## Ein MultiMesh aus skalierten Einheits-Würfeln: je Kasten eine Instanz.
## [colors] und [customs] müssen die gleiche Länge wie [boxes] haben oder leer
## sein; beides wird vor der Instanzanzahl gesetzt.
func _multimesh(
	node_name: String,
	boxes: Array[AABB],
	colors: Array[Color],
	customs: Array[Color],
	material: Material
) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = not customs.is_empty()
	mm.mesh = box
	mm.instance_count = boxes.size()
	for i: int in boxes.size():
		var b: AABB = boxes[i]
		var basis := Basis.from_scale(b.size)
		mm.set_instance_transform(i, Transform3D(basis, b.get_center()))
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst


## Ein Kasten über einem Rechteck der xz-Ebene mit Unterkante [y].
static func _box_on_rect(rect: Rect2, y: float, height: float) -> AABB:
	return AABB(
		Vector3(rect.position.x, y, rect.position.y), Vector3(rect.size.x, height, rect.size.y)
	)


## Hauptkörper und zurückgesetztes Dachgeschoss; pro Kasten eine Instanz.
func _build_facades(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for spec: BuildingSpec in specs:
		if spec.crane:
			continue
		_boxes_with_custom(
			_box_on_rect(spec.footprint, 0.0, spec.height), spec, boxes, colors, customs
		)
		if spec.has_setback:
			_boxes_with_custom(
				_box_on_rect(spec.setback, spec.height, spec.setback_height),
				spec,
				boxes,
				colors,
				customs
			)
		if spec.wing.size.x > 0.0:
			_boxes_with_custom(
				_box_on_rect(spec.wing, 0.0, spec.height * WING_HEIGHT),
				spec,
				boxes,
				colors,
				customs
			)
	return _multimesh("Facades", boxes, colors, customs, _facade_material())


## Hängt eine Fassade-Box samt Farb- und Datenvektor an die Listen.
func _boxes_with_custom(
	box: AABB, spec: BuildingSpec, boxes: Array[AABB], colors: Array[Color], customs: Array[Color]
) -> void:
	boxes.append(box)
	colors.append(spec.base_color)
	customs.append(_facade_custom(spec))


## Der Datenvektor r=Seed, g=Leuchtdichte, b=volles Licht ist KEine Farbe.
func _facade_custom(spec: BuildingSpec) -> Color:
	var c := Color.BLACK
	c.r = spec.window_seed
	c.g = spec.window_density
	c.b = 1.0 if spec.full_lit else 0.0
	return c


## ShaderMaterial mit den Fensterfarben aus der [NeonPalette].
func _facade_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FACADE_SHADER
	mat.set_shader_parameter(&"window_warm", NeonPalette.WINDOW_WARM)
	mat.set_shader_parameter(&"window_cool", NeonPalette.WINDOW_COOL)
	mat.set_shader_parameter(&"window_magenta", NeonPalette.WINDOW_MAGENTA)
	mat.set_shader_parameter(&"window_dark", NeonPalette.WINDOW_DARK)
	mat.set_shader_parameter(&"roof_color", NeonPalette.ROOF)
	mat.set_shader_parameter(&"window_energy", WINDOW_ENERGY)
	return mat


## Dachbauteile und Wassertanks aller Specs in einem MultiMesh.
func _build_props(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for spec: BuildingSpec in specs:
		boxes.append_array(spec.roof_units)
		boxes.append_array(spec.tanks)
	return _multimesh("RoofProps", boxes, colors, customs, _prop_material())


## Antennenmasten über der obersten Fläche.
func _build_masts(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for spec: BuildingSpec in specs:
		if spec.has_antenna:
			boxes.append(_mast_box(spec))
	return _multimesh("Masts", boxes, colors, customs, _prop_material())


## Mastmittelpunkt: mittig auf der Dachfläche, Unterkante = Dachoberkante.
func _mast_box(spec: BuildingSpec) -> AABB:
	var c: Vector2 = spec.top_rect().get_center()
	var y: float = spec.top_height()
	return AABB(Vector3(c.x - MAST_SIZE.x * HALF, y, c.y - MAST_SIZE.z * HALF), MAST_SIZE)


## Blinklicht auf Kran, Spitze oder Antennenmast: eine Instanz je Leuchtkote.
func _build_beacons(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for spec: BuildingSpec in specs:
		if not spec.crane and not spec.has_spire and not spec.has_antenna:
			continue
		var center := spec.footprint.get_center() if spec.crane else spec.top_rect().get_center()
		var top := _beacon_top(spec)
		var half := BEACON_SIZE * HALF
		var base := Vector3(center.x - half, top - half, center.y - half)
		boxes.append(AABB(base, Vector3(BEACON_SIZE, BEACON_SIZE, BEACON_SIZE)))
		colors.append(NeonPalette.SIGNAL_RED)
		customs.append(_beacon_custom(spec))
	return _multimesh(
		"Beacons", boxes, colors, customs, _glow_material(BEACON_ENERGY, BEACON_CYCLE, BEACON_ON)
	)


## Oberkante des Blinklichts: Kran masttop, Turm spitzenende oder Antennenmast.
func _beacon_top(spec: BuildingSpec) -> float:
	if spec.crane:
		return spec.height
	if spec.has_spire:
		return spec.top_height() + spec.spire_height
	return spec.top_height() + MAST_SIZE.y


## Nur r (Phasenversatz) ist als Datenvektor gemeint, keine Farbe.
func _beacon_custom(spec: BuildingSpec) -> Color:
	var c := Color.BLACK
	c.r = spec.antenna_phase
	return c


## Glow-ShaderMaterial; [cycle] = 0 bedeutet konstantes Leuchten.
func _glow_material(energy: float, cycle: float, on_time: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", energy)
	mat.set_shader_parameter(&"cycle", cycle)
	mat.set_shader_parameter(&"on_time", on_time)
	return mat


## Stumpfes Material für Dachrequisiten und Maste.
func _prop_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.ROOF_PROP
	mat.roughness = 1.0
	return mat


## Vier Neonleisten am Dachrand der obersten Fläche.
func _build_neon(specs: Array[BuildingSpec]) -> MultiMeshInstance3D:
	var boxes: Array[AABB] = []
	var colors: Array[Color] = []
	var customs: Array[Color] = []
	for spec: BuildingSpec in specs:
		if spec.neon_edge:
			var bars: Array[AABB] = _neon_bars(spec.top_rect(), spec.top_height())
			boxes.append_array(bars)
			for _i: int in NEON_BAR_COUNT:
				colors.append(spec.neon_color)
	return _multimesh(
		"NeonEdges",
		boxes,
		colors,
		customs,
		_glow_material(NEON_ENERGY, NEON_STATIC_CYCLE, NEON_STATIC_ON)
	)


## Die vier Leisten (Nord, Süd, West, Ost) mit Unterkante [y] und Dicke [t].
func _neon_bars(rect: Rect2, y: float) -> Array[AABB]:
	var t: float = NEON_THICKNESS
	var bars: Array[AABB] = []
	bars.append(AABB(Vector3(rect.position.x, y, rect.position.y), Vector3(rect.size.x, t, t)))
	bars.append(AABB(Vector3(rect.position.x, y, rect.end.y - t), Vector3(rect.size.x, t, t)))
	bars.append(AABB(Vector3(rect.position.x, y, rect.position.y), Vector3(t, t, rect.size.y)))
	bars.append(AABB(Vector3(rect.end.x - t, y, rect.position.y), Vector3(t, t, rect.size.y)))
	return bars
