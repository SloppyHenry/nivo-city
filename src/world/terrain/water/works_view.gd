class_name WorksView
extends Node3D
## Visible water structures and falls: walls, quays, basins and dams ([WorksMesh]; a modelled
## piece from [method WorksMesh.model_path] replaces the generated one where it exists), the
## lake behind each dam, the dam overflow and the waterfalls and rapids of all rivers
## ([FallsMesh]). Rebuilt by [WaterView] together with the rivers and lakes.

const FALLS_SHADER: Shader = preload("res://src/world/terrain/water/falls.gdshader")

## Number of structures shown and of falls found.
var work_count := 0
var fall_count := 0

var _stone := StandardMaterial3D.new()
var _glow := StandardMaterial3D.new()
var _road := StandardMaterial3D.new()
var _sheet := ShaderMaterial.new()
var _spray := ShaderMaterial.new()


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


## Rebuilds everything for [param f]; [param lake_mat] draws the dam lakes.
func rebuild(f: HeightField, lake_mat: Material) -> void:
	for c: Node in get_children():
		c.queue_free()
	work_count = 0
	fall_count = 0
	var works := f.waters.works
	for w: Dictionary in works.list:
		_add_work(f, w, lake_mat)
		work_count += 1
	for r: PackedFloat32Array in f.waters.rivers:
		var arrs := FallsMesh.river(r, works.step)
		fall_count += WorksBuild.falls(r, works.step).size() / 4
		_add(arrs[0], _sheet)
		_add(arrs[1], _spray)


func _add_work(f: HeightField, w: Dictionary, lake_mat: Material) -> void:
	var kind := str(w["art"])
	if kind == "staumauer":
		var parts := WorksMesh.dam(w, f)
		if not _models(w, kind):
			_add_tool(parts[0], _stone)
		_add_tool(parts[1], _glow)
		_add_tool(parts[2], _road)
		_add(WaterMesh.lake(f, w), lake_mat)
		_overflow(f, w)
		return
	var surfaces := WorksMesh.wall(w)
	if not _models(w, "kai" if kind == "becken" else kind):
		_add_tool(surfaces[0], _stone)
	if surfaces[1] != null:
		_add_tool(surfaces[1], _glow)
	if kind == "becken":
		_add(WorksMesh.basin_water(w), lake_mat)


## Overflow of a dam: water falls from the middle of the crest down the air side.
func _overflow(f: HeightField, w: Dictionary) -> void:
	var pts: PackedVector2Array = w["punkte"]
	var mid := (pts[0] + pts[1]) * 0.5
	var d := (pts[1] - pts[0]).normalized()
	var down := Vector2(-d.y, d.x)
	if w.has("see") and down.dot((w["see"] as Vector2) - mid) > 0.0:
		down = -down
	var lip := mid + down * WorksMesh.DAM_TOP * 0.5
	var foot := lip + down * 6.0
	var sheet := SurfaceTool.new()
	var spray := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	spray.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lv := Vector2(float(w["pegel"]), f.height_at(foot.x, foot.y) + 0.2)
	FallsMesh.add(sheet, spray, lip, foot, 3.0, lv, 1.0)
	_add_tool(sheet, _sheet)
	_add_tool(spray, _spray)
	fall_count += 1


## Places modelled pieces along [param w] if a model for [param kind] exists; true if so.
func _models(w: Dictionary, kind: String) -> bool:
	var path := WorksMesh.model_path(kind)
	if path.is_empty():
		return false
	var scene := load(path) as PackedScene
	var pts: PackedVector2Array = w["punkte"]
	var y := float(w["krone"]) - TerrainMesh.SINK
	for i: int in pts.size() - 1:
		var n := ceili(pts[i].distance_to(pts[i + 1]) / WorksMesh.PIECE)
		for k: int in n:
			var p := pts[i].lerp(pts[i + 1], (k + 0.5) / n)
			var node := scene.instantiate() as Node3D
			node.position = Vector3(p.x, y, p.y)
			node.rotation.y = -(pts[i + 1] - pts[i]).angle()
			add_child(node)
	return true


func _add_tool(st: SurfaceTool, mat: Material) -> void:
	var m := st.commit()
	if m.get_surface_count() > 0:
		_add(m.surface_get_arrays(0), mat)


func _add(arrays: Array, mat: Material) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
