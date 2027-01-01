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
## Share of the usual quarter side for the GLB poles: all poles of a quarter show the stage of the
## nearest one, so smaller quarters leave fewer full poles around the player.
const POLE_CELL := 0.5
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
## Glow of the lamp glass: just above the glow threshold. Stronger glass turns into a white
## ball that swallows the lamp and the facade behind it.
const HEAD_ENERGY: float = 1.4
## Radius of the light spot on the ground (m); the spot runs out softly.
const GROUND_RADIUS: float = 6.5
## Position of the ground spot: just above the sidewalk (curb height 0.18).
const GROUND_Y: float = 0.2
## Opacity of the additive ground spot; several spots overlap near the camera.
const GROUND_OPACITY: float = 0.3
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
## The light spots on the ground.
var _ground: QuarterBatchNode = null
## The map's block spacing for the quarter rectangles.
var _spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Builds poles, heads, ground spot and light budget from a finished layout
## (city: [GraphLampLayout]); [spacing] = edge length of the quarter batches.
func build_layout(
	layout: LampLayout, spacing: float = QuarterBatchNode.DEFAULT_SPACING
) -> StreetLamps:
	for child: Node in get_children():
		child.queue_free()
	for job: Callable in jobs(layout, spacing):
		job.call()
	light_ground()
	return self


## The same as steps for an empty node in the tree, but for [method light_ground].
func jobs(fresh: LampLayout, spacing: float) -> Array[Callable]:
	_spacing = spacing
	layout = fresh
	return [
		_add_poles,
		func() -> void: add_child(_build_heads(layout)),
		func() -> void: add_child(_build_cones(layout)),
		_add_budget,
	]


func _add_poles() -> void:
	var poles := _build_poles(layout)
	add_child(poles)
	# The light sits inside the housing: its own lamp must not shadow it (option `shadows` HIGH).
	for batch: Node in poles.get_children():
		batch.call(&"disable_shadows")
	# A light layer of snow on the lamp heads and arms.
	SnowCapCover.cover_multimesh(poles)


## Light spots and light map of these lamps.
func light_ground() -> void:
	var places: Array[Transform3D] = []
	for foot: Vector3 in layout.positions:
		places.append(LampSpots.level(foot))
	_ground = null
	_show_ground(places)


func _add_budget() -> void:
	budget = LightBudget.new()
	budget.name = "LightBudget"
	add_child(budget)
	var sources: Dictionary = _light_sources(layout)
	budget.setup(sources.points, sources.colors, sources.heights)


## Glow ShaderMaterial for the glass of the lamps; without blinking.
static func _head_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"energy", HEAD_ENERGY)
	mat.set_shader_parameter(&"cycle", HEAD_CYCLE)
	mat.set_shader_parameter(&"on_time", HEAD_ON_TIME)
	return mat


## ShaderMaterial for the additive light spot on the ground.
func _ground_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	mat.set_shader_parameter(&"opacity", GROUND_OPACITY)
	return mat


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
				_spacing * POLE_CELL,
				QuarterBatchNode.ROLE_MID
			)
		)
		var near := parent.get_child(-1) as QuarterBatchNode
		near.end_override = pole_end(_spacing * POLE_CELL, QuarterBatchNode.CELLS)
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
			_head_material(),
			_spacing,
			QuarterBatchNode.ROLE_GLOW
		)
		batch.disable_shadows()
		parent.add_child(batch)
	return parent


## The light spots lie on the drawn sidewalks of [param road] from now on.
func follow(road: RoadHeight) -> void:
	LampSpots.attach(self, layout, road, _show_ground)


## The next scene has its own lamps.
func _exit_tree() -> void:
	LampLight.clear()


func _show_ground(places: Array[Transform3D]) -> void:
	if _ground != null:
		_ground.queue_free()
	_ground = _build_ground(places)
	add_child(_ground)
	LampLight.show(places, layout.colors)


## Light spots on the ground: one instance per lamp, casts no shadow.
func _build_ground(places: Array[Transform3D]) -> QuarterBatchNode:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * GROUND_RADIUS * DIAMETER_FACTOR
	var node := QuarterBatchNode.build(
		"GroundGlow",
		plane,
		places,
		layout.colors,
		QuarterBatchNode.EMPTY_CUSTOMS,
		_ground_material(),
		_spacing,
		QuarterBatchNode.ROLE_GLOW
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
