class_name WorksView
extends Node3D
## Visible water structures and falls: walls, quays, basins and dams as modelled parts
## ([WorksModels], placed by [WorksPieces]) or, where a model is missing, generated geometry
## ([WorksMesh]); the lake behind each dam, the dam overflow and the waterfalls and rapids of
## all rivers ([FallsMesh]). Rebuilt by [WaterView] together with the rivers and lakes;
## structures that stay the same are kept.

const FALLS_SHADER: Shader = preload("res://src/world/terrain/water/falls.gdshader")

## The sheet of the lake reaches into a harbour basin. The basin lies this much higher (m) and
## is drawn first, so exactly one of the two is seen.
const BASIN_LIFT := 0.02

## Number of structures shown and of falls found.
var work_count := 0
var fall_count := 0
## Water of the harbour basins.
var basin_material := WaterMaterial.new(WaterMaterial.Kind.BASIN)

var _stone := StandardMaterial3D.new()
var _glow := StandardMaterial3D.new()
var _road := StandardMaterial3D.new()
var _deck := ShaderMaterial.new()
var _sheet := ShaderMaterial.new()
var _spray := ShaderMaterial.new()
var _parts: Array = []
var _pieces := WorksPieces.new()
## What the structures standing here were built for: list, step, ground.
var _built: Array = []
var _falls: Array[Node] = []


func _ready() -> void:
	name = "Wasserbau"
	for m: StandardMaterial3D in [_stone, _glow, _road]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_stone.albedo_color = NeonPalette.STONE.lightened(0.25)
	_glow.albedo_color = NeonPalette.BRIDGE_GLOW
	_road.albedo_color = NeonPalette.ASPHALT
	for m: ShaderMaterial in [_sheet, _spray]:
		m.shader = FALLS_SHADER
		m.set_shader_parameter(
			&"water_color", NeonPalette.WATER.lerp(NeonPalette.WATER_SPARK, 0.25)
		)
		m.set_shader_parameter(
			&"foam_color", NeonPalette.WATER_SPARK.lerp(NeonPalette.MARKING_WHITE, 0.4)
		)
	_spray.set_shader_parameter(&"spray", 1.0)
	# Deck plate behind walls: drawn like the terrain (same shader, patterns and snow).
	_deck.shader = load("res://src/world/terrain/terrain.gdshader") as Shader
	TerrainGround.dress(_deck)
	SnowLayer.put_on(_deck)
	add_child(_pieces)


## Rebuilds everything for [param f]; [param lake_mat] draws the dam lakes.
func rebuild(f: HeightField, lake_mat: Material) -> void:
	WaveSources.clear_falls()
	fall_count = 0
	for c: Node in _falls:
		c.queue_free()
	_falls = []
	var works := f.waters.works
	var now := [works.list.duplicate(true), works.step, f.heights, works.ladders.duplicate(true)]
	# The water falling over a dam makes waves, so dams always come anew.
	if now != _built or works.list.any(func(w: Dictionary) -> bool: return w["art"] == "staumauer"):
		_built = now
		_show_works(f, lake_mat)
	var before := get_child_count()
	for r: PackedFloat32Array in f.waters.rivers:
		var arrs := FallsMesh.river(r, works.step)
		fall_count += WorksBuild.falls(r, works.step).size() / 4
		_add(arrs[0], _sheet)
		_add(arrs[1], _spray)
	_falls = get_children().slice(before)


func _show_works(f: HeightField, lake_mat: Material) -> void:
	for c: Node in get_children():
		if c != _pieces:
			c.queue_free()
	_parts = []
	work_count = 0
	for w: Dictionary in f.waters.works.list:
		_add_work(f, w, lake_mat)
		work_count += 1
	_add_ladders(f.waters.works.ladders)
	_pieces.show_parts(_parts)


func _add_ladders(list: Array[Dictionary]) -> void:
	var placed := WaterLadderMesh.parts(list)
	_parts.append_array(placed)
	if placed.is_empty() and not list.is_empty():
		var bars := WaterLadderMesh.bars(list)
		_add_tool(bars[0], _stone)
		_add_tool(bars[1], _glow)


## Number of placed model instances (tests).
func model_count() -> int:
	return _pieces.part_count()


func _add_work(f: HeightField, w: Dictionary, lake_mat: Material) -> void:
	var kind := str(w["art"])
	if kind == "staumauer":
		var parts := WorksMesh.dam(w, f)
		var down := _down(w)
		var placed := WorksModels.dam(w, f, down)
		if placed.is_empty():
			_add_tool(parts[0], _stone)
			_add_tool(parts[1], _glow)
			_add_tool(parts[2], _road)
		_parts.append_array(placed)
		_add(WaterMesh.lake(f, w), lake_mat)
		_overflow(f, w, down, placed)
		return
	_add_tool(WorksDeck.build(w, f), _deck)
	var surfaces := WorksMesh.wall(w)
	var pieces := WorksModels.wall(w)
	if pieces.is_empty():
		_add_tool(surfaces[0], _stone)
		if surfaces[1] != null:
			_add_tool(surfaces[1], _glow)
	_parts.append_array(pieces)
	if kind == "becken":
		_add(WorksMesh.basin_water(w), basin_material, BASIN_LIFT)


## Direction from the lake of dam [param w] to its air side.
func _down(w: Dictionary) -> Vector2:
	var pts: PackedVector2Array = w["punkte"]
	var mid := (pts[0] + pts[1]) * 0.5
	var d := (pts[1] - pts[0]).normalized()
	var down := Vector2(-d.y, d.x)
	if w.has("see") and down.dot((w["see"] as Vector2) - mid) > 0.0:
		down = -down
	return down


## Overflow of a dam: water falls from the middle of the crest down the air side, in the
## chute of the modelled overflow if one is placed ([param placed]).
func _overflow(f: HeightField, w: Dictionary, down: Vector2, placed: Array) -> void:
	var pts: PackedVector2Array = w["punkte"]
	var sheet := SurfaceTool.new()
	var spray := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	spray.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spill := WorksModels.path("ueberlauf")
	if not spill.is_empty() and placed.any(func(p: Array) -> bool: return p[0] == spill):
		var fl := WorksModels.fall(w, f, down, _anchors(spill))
		var lv := Vector2(float(fl[3]), float(fl[4]) + 0.2)
		FallsMesh.add(sheet, spray, fl[0], fl[1], float(fl[2]), lv, 1.0)
	else:
		var lip := (pts[0] + pts[1]) * 0.5 + down * WorksMesh.DAM_TOP * 0.5
		var foot := lip + down * 6.0
		var lv := Vector2(float(w["pegel"]), f.height_at(foot.x, foot.y) + 0.2)
		FallsMesh.add(sheet, spray, lip, foot, 3.0, lv, 1.0)
	_add_tool(sheet, _sheet)
	_add_tool(spray, _spray)
	fall_count += 1


## Waterfall anchors of the overflow model (root extra `wasserfall_json`), else the defaults.
func _anchors(file: String) -> Dictionary:
	var root := (load(file) as PackedScene).instantiate()
	var out: Dictionary = WorksModels.FALL
	for n: Node in [root] + root.get_children():
		var ex: Variant = n.get_meta(&"extras", {})
		if ex is Dictionary and (ex as Dictionary).has("wasserfall_json"):
			var j: Variant = JSON.parse_string(str(ex["wasserfall_json"]))
			if j is Dictionary:
				out = j
	root.free()
	return out


func _add_tool(st: SurfaceTool, mat: Material) -> void:
	var m := st.commit()
	if m.get_surface_count() > 0:
		_add(m.surface_get_arrays(0), mat)


func _add(arrays: Array, mat: Material, lift: float = 0.0) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position.y = lift
	if mat is WaterMaterial:
		inst.layers = 1 << (CityMirror.WATER_LAYER - 1)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
