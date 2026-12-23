class_name StreetLamps
extends Node3D
## All street lamps of the city as quarter batches plus a light budget.
##
## The poles are GLB MultiMeshes per lamp type (StreetLampAssets:
## strassenlaterne/doppellaterne/laterne_alt), the arm faces the
## roadway. The glass of the lamps and the ground light spot are glow batches; the
## light points sit at the GLB extras (lichthoehe_m/ausleger_m), the
## real lights are handled by a [LightBudget] child with its own height per source.

## Up to here (m) the pole shows its GLB model, beyond that only the rod inside its shaft.
const POLE_DETAIL_END := 140.0
## Edge length of the far rod (m), at most the shaft minus [constant STICK_INSET].
const POLE_STICK_WIDTH := 0.2
## The far rod stays this much thinner than the shaft (m).
const STICK_INSET := 0.02
## Glow shader for the lamp heads (instance color x energy).
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Additive shader for the light spot on the ground.
const GROUND_SHADER: Shader = preload("res://assets/shaders/ground_glow.gdshader")
## Soft light cone in the air below each lamp head.
const CONE_SHADER: Shader = preload("res://assets/shaders/light_cone.gdshader")
## Cone radius at the ground and right below the head (m).
const CONE_RADIUS := 2.4
const CONE_TOP := 0.18
## Glow of the lamp head: the look reference glows × 3.2, but its values
## clip to white. Godot's tonemap pushes them down; 7.5 appears white as in the
## reference and its glow also reaches 260 m as a light point.
const HEAD_ENERGY: float = 7.5
## Glow of the lanterns whose glass is seen from all sides (old lantern, box): it is far
## larger than the glass under an arm and would drown its own frame at [constant HEAD_ENERGY].
const LANTERN_ENERGY: float = 2.6
## Radius of the light spot on the ground as in the look reference: r = 3.
const GROUND_RADIUS: float = 3.0
## Position of the ground spot: just above the sidewalk (curb height 0.18).
const GROUND_Y: float = 0.2
## Opacity of the additive ground spot: the look reference uses 0.42; several spots
## overlap near the camera, hence 0.22 instead of 0.6.
const GROUND_OPACITY: float = 0.22
## Diameter multiple of the ground spot relative to the radius.
const DIAMETER_FACTOR: float = 2.0
## Lamp heads never blink: cycle and on-share stay at zero.
const HEAD_CYCLE: float = 0.0
## On-share for non-blinking lamp heads.
const HEAD_ON_TIME: float = 0.0
## Empty color list for parts without instance colors.
const EMPTY_COLORS: Array[Color] = []

## The lamps' light budget; the zone props register their own sources.
var budget: LightBudget = null
## The lamp layout of the last build (distance of the furniture to lamps).
var layout: LampLayout = null
## The map's block spacing for the quarter rectangles.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Builds poles, heads, ground spot and light budget from a finished layout
## (city: [GraphLampLayout]); [spacing] = edge length of the quarter batches.
func build_layout(layout: LampLayout, spacing: float = QuarterBatchNode.DEFAULT_SPACING) -> void:
	_spacing = spacing
	for child: Node in get_children():
		child.queue_free()
	self.layout = layout
	var poles := _build_poles(layout)
	add_child(poles)
	# The light sits inside the housing: its own lamp must not shadow it (option `shadows` HIGH).
	for batch: Node in poles.get_children():
		batch.call(&"disable_shadows")
	# A light layer of snow on the lamp heads and arms.
	SnowCapCover.cover_multimesh(poles)
	add_child(_build_heads(layout))
	add_child(_build_ground(layout))
	add_child(_build_cones(layout))
	budget = LightBudget.new()
	budget.name = "LightBudget"
	add_child(budget)
	var sources: Dictionary = _light_sources(layout)
	budget.setup(sources.points, sources.colors, sources.heights)


## Glow ShaderMaterial for the glass of lamp type [param kind]; without blinking.
static func _head_material(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	var lantern := kind == LampLayout.Kind.OLD or kind == LampLayout.Kind.BOX
	mat.set_shader_parameter(&"energy", LANTERN_ENERGY if lantern else HEAD_ENERGY)
	mat.set_shader_parameter(&"cycle", HEAD_CYCLE)
	mat.set_shader_parameter(&"on_time", HEAD_ON_TIME)
	return mat


## ShaderMaterial for the additive light spot on the ground.
func _ground_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter(&"opacity", GROUND_OPACITY)
	return mat


## Plain rod at pole height for the distance: the GLB pole has hundreds of triangles,
## beyond [constant POLE_DETAIL_END] only one or two pixels of them are visible.
## Far rod of lamp type [kind]: inside the GLB shaft ([method StreetLampAssets.pole_foot]),
## which does not stand at the lamp origin; so rod and pole never show as two poles
## where near and far stage overlap.
static func _pole_stick(kind: int) -> Mesh:
	var top := StreetLampAssets.pole_top(kind)
	var foot := StreetLampAssets.pole_foot(kind)
	var width := minf(POLE_STICK_WIDTH, minf(foot.size.x, foot.size.y) - STICK_INSET)
	var box := BoxMesh.new()
	box.size = Vector3(width, top, width)
	var st := SurfaceTool.new()
	var center := foot.get_center()
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(center.x, top * 0.5, center.y)))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL_DARK
	st.set_material(mat)
	return st.commit()


## View end of poles and rods. The engine measures to the middle of a quarter of [param cells]
## block cells, so its corner is added: otherwise the pole in front of the player fades out at
## the edge of a quarter.
static func pole_end(spacing: float, cells: int) -> float:
	return POLE_DETAIL_END + spacing * cells * sqrt(0.5)


## GLB poles: one quarter batch per lamp type with the GLB pole mesh. The rods inside the
## shafts are always drawn, so no pole is missing between the near and the far stage.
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
				QuarterBatchNode.ROLE_MID
			)
		)
		var near := parent.get_child(-1) as QuarterBatchNode
		near.end_override = pole_end(_spacing, QuarterBatchNode.CELLS)
		var stick := _pole_stick(kind)
		parent.add_child(
			FarBatchNode.build(
				"PoleSticks%d" % kind,
				stick,
				transforms,
				_spacing,
				0.0,
				QuarterBatchNode.ROLE_MID,
				pole_end(_spacing, FarBatchNode.CELLS)
			)
		)
	return parent


## Glowing glass of the lamps: one batch per lamp type, one instance per lamp.
func _build_heads(layout: LampLayout) -> Node3D:
	var parent := Node3D.new()
	parent.name = "Heads"
	for kind: int in StreetLampAssets.GLB_PATHS.size():
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		for i: int in layout.count():
			if layout.kinds[i] == kind:
				transforms.append(
					StreetLampAssets.glb_placement(layout.positions[i], layout.facings[i])
				)
				colors.append(layout.colors[i])
		if transforms.is_empty():
			continue
		var batch := QuarterBatchNode.build(
			"Heads%d" % kind,
			StreetLampAssets.glass_mesh(kind),
			transforms,
			colors,
			QuarterBatchNode.EMPTY_CUSTOMS,
			_head_material(kind),
			_spacing,
			QuarterBatchNode.ROLE_GLOW
		)
		batch.disable_shadows()
		parent.add_child(batch)
	return parent


## Light spot on the ground: one instance per lamp, casts no shadow.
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


## Light cones: one open cylinder per light point, from the head to the ground.
func _build_cones(layout: LampLayout) -> QuarterBatchNode:
	var cone := CylinderMesh.new()
	cone.top_radius = CONE_TOP
	cone.bottom_radius = CONE_RADIUS
	cone.height = 1.0
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 16
	cone.rings = 1
	var mat := ShaderMaterial.new()
	mat.shader = CONE_SHADER
	var sources: Dictionary = _light_sources(layout)
	var transforms: Array[Transform3D] = []
	for i: int in sources.points.size():
		var h: float = sources.heights[i]
		var at: Vector3 = sources.points[i] + Vector3.UP * h * 0.5
		transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), at))
	var node := QuarterBatchNode.build(
		"LightCones",
		cone,
		transforms,
		sources.colors,
		QuarterBatchNode.EMPTY_CUSTOMS,
		mat,
		_spacing,
		QuarterBatchNode.ROLE_GLOW
	)
	node.disable_shadows()
	return node


## Light points of all lamps: world position (y = pole foot), color and height per
## point — the height comes from the GLB extras of the lamp type.
func _light_sources(layout: LampLayout) -> Dictionary:
	var points: Array[Vector3] = []
	var colors: Array[Color] = []
	var heights: Array[float] = []
	for i: int in layout.count():
		var placement := StreetLampAssets.glb_placement(layout.positions[i], layout.facings[i])
		for offset: Vector3 in StreetLampAssets.light_offsets(layout.kinds[i]):
			var w: Vector3 = placement * offset
			var base: float = layout.positions[i].y
			points.append(Vector3(w.x, base, w.z))
			heights.append(w.y - base)
			colors.append(layout.colors[i])
	return {"points": points, "colors": colors, "heights": heights}


## A quarter batch of identical meshes: one instance per point.
## [colors] empty = no instance colors, otherwise same index as [points].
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
