@tool
class_name StreetBuilder
extends Node3D
## Builds the street network from the plan as meshes: one
## MeshInstance3D per material (asphalt, sidewalk, curb, markings, median,
## square paving). Uses [StreetMesher], [StreetMarkings], [StreetPlazas].

const PLAN := "res://resources/city/street_plan.json"
## Seed for the asphalt speckle.
const SEED := 4242

## Plan file; city 2 (Kronhöhe) uses `res://resources/karten/kronhoehe/street_plan.json`.
@export var plan_path: String = PLAN
## Show generated street meshes live inside the Godot 3D editor viewport.
@export var editor_preview: bool = true:
	set(value):
		editor_preview = value
		if Engine.is_editor_hint() and is_inside_tree():
			_sync_editor_preview()

## After [method build]: surface name -> triangle count.
var tri_counts := {}
## After [method build]: plan and street graph (lamps, traffic lights, traffic).
var plan: StreetPlanData = null
var graph: StreetGraph = null
## After [method build]: lamp positions (from the cache or new).
var lamp_layout: LampLayout = null
## Terrain of the plan ([TerrainHeight] with `meta.terrain`, otherwise flat).
var ground: GroundHeight = GroundHeight.new()


func _ready() -> void:
	if Engine.is_editor_hint():
		_sync_editor_preview.call_deferred()
		return
	build()


func _sync_editor_preview() -> void:
	clear_meshes()
	if editor_preview:
		build()


## Removes all built meshes without rebuilding.
func clear_meshes() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	tri_counts = {}


## Removes all built meshes and rebuilds (live reload of the editor).
func rebuild() -> void:
	clear_meshes()
	build()


## Loads the plan, builds graph and meshes and attaches the MeshInstances.
func build() -> void:
	LoadReport.step("Straßennetz", 0.08)
	ground = TerrainHeight.for_plan(plan_path)
	plan = StreetPlanData.load_file(plan_path, ground)
	if ground is TerrainHeight:
		ground = ConformedHeight.create(plan, ground)
	var surf := StreetMeshCache.load_or_build(plan, plan_path, ground)
	lamp_layout = surf["lamps"]
	lamp_layout.lift_to(ground)
	LoadReport.step("Straßenflächen", 0.16)
	# Mesh first, publish the graph after: traffic never sees it inside the sweep scope.
	var plazas := StreetPlazas.build(surf["graph"], plan)
	graph = surf["graph"]
	graph.stops = plan.stops  # the cache does not keep them
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var slabs := RoadTextures.wet_slabs()
	_add("Asphalt", surf["asphalt"], RoadTextures.wet_asphalt(rng))
	_add("Gehweg", surf["sidewalk"], slabs)
	_add("Kantstein", surf["curb"], RoadTextures.wet_curb())
	_add("MarkierungWeiss", surf["white"], _flat(NeonPalette.MARKING_WHITE))
	_add("MarkierungGelb", surf["yellow"], _flat(NeonPalette.MARKING_YELLOW))
	_add("Mittelstreifen", surf["median"], _flat(NeonPalette.GRASS))
	_add("Pflaster", plazas.paved, slabs)
	_add_paths(plan)
	_add_stairs(plan)
	_add_bridges(surf)
	_add_tracks(surf)
	_add_ground()


func _add(label: String, surf: StreetMesher.Surface, mat: Material) -> void:
	tri_counts[label] = surf.tris
	if surf.tris == 0:
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = surf.verts
	arrays[Mesh.ARRAY_TEX_UV] = surf.uvs
	arrays[Mesh.ARRAY_INDEX] = surf.indices
	var nrm := surf.normals
	if nrm.size() != surf.verts.size():
		nrm = TerrainMesh.normals(surf.verts, surf.indices)
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays = GroundOpenings.cut(arrays)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = mesh
	inst.material_override = mat
	add_child(inst)
	if label == "Kantstein":
		# Soft snow banks along the kerbs (built in the background).
		SnowCaps.request(
			mesh,
			func(caps: ArrayMesh) -> void:
				if caps != null and is_instance_valid(inst):
					var bank := MeshInstance3D.new()
					bank.name = "Schneewall"
					bank.mesh = caps
					bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					inst.add_child(bank)
					SnowCapSwitch.add(bank),
			SnowCaps.BANK,
			inst
		)


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = RoadTextures.ROUGHNESS
	StreetLight.put_on(mat, color)
	SnowLayer.put_on(mat)
	return mat


## Bridge walls, piers and parapet neon ([BridgeMesher]).
func _add_bridges(b: Dictionary) -> void:
	var mat := _flat(NeonPalette.BRIDGE)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add("Bruecke", b["deck"], mat)
	_add("BrueckeLicht", b["bridge_glow"], _glow(NeonPalette.BRIDGE_GLOW))


## Gleise: Bett, Schwellen, Schienen, Neonkante ([TrackMesher]).
func _add_tracks(t: Dictionary) -> void:
	var keys := ["bed", "sleeper", "rail"]
	var colors := [NeonPalette.TRACK_BED, NeonPalette.TRACK_SLEEPER, NeonPalette.TRACK_RAIL]
	for k: int in 3:
		var mat := _flat(colors[k])
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add("Gleis_" + keys[k], t[keys[k]], mat)
	_add("GleisLicht", t["track_glow"], _glow(NeonPalette.TRACK_GLOW))


## Park, gravel and forest paths with glowing edges ([PathMesher]).
func _add_paths(plan: StreetPlanData) -> void:
	var paths := PathMesher.build(plan)
	var looks := {
		StreetGraph.Class.FOOTPATH: ["Parkweg", NeonPalette.PATH_PARK, NeonPalette.PATH_GLOW_PARK],
		StreetGraph.Class.GRAVEL:
		["Schotterweg", NeonPalette.PATH_GRAVEL, NeonPalette.PATH_GLOW_GRAVEL],
		StreetGraph.Class.FOREST:
		["Waldweg", NeonPalette.PATH_FOREST, NeonPalette.PATH_GLOW_FOREST],
	}
	for cls: int in looks:
		var look: Array = looks[cls]
		_add(look[0], paths[cls]["surface"], _path_material(cls, look[1]))
		_add(look[0] + "Licht", paths[cls]["glow"], _glow(look[2]))


## Stairs with neon edges ([StairsMesher]).
func _add_stairs(plan: StreetPlanData) -> void:
	var st := StairsMesher.build(plan)
	var mat := _flat(NeonPalette.STAIRS)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add("Treppe", st["surface"], mat)
	_add("TreppeLicht", st["glow"], _glow(NeonPalette.STAIRS_GLOW))


## Gravel and soil patterns ([PathTextures]); park path single-colored.
func _path_material(cls: int, color: Color) -> Material:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + cls
	match cls:
		StreetGraph.Class.GRAVEL:
			return PathTextures.material(PathTextures.gravel(rng))
		StreetGraph.Class.FOREST:
			return PathTextures.material(PathTextures.forest(rng))
	return _flat(color)


func _glow(color: Color) -> StandardMaterial3D:
	var mat := _flat(color)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	return mat


## Ground below the network, so the preview doesn't hang in empty space: flat
## surroundings up to the horizon ([WorldGround]), on the mountain (Kronhöhe) a
## terrain grid from [member ground].
func _add_ground() -> void:
	if ground is ConformedHeight:
		_add("Gelaende", TerrainMesh.build(ground), _flat(NeonPalette.GRASS))
		return
	var world := WorldGround.new()
	world.name = "Umgebung"
	add_child(world)
