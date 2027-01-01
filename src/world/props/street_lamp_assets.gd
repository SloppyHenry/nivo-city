class_name StreetLampAssets
extends RefCounted
## GLB poles, glowing glass and light points of the street lamps: the pole with its
## lantern housing is GlbFlattener.flatten(laterne) without the lampe parts, the lampe
## parts are the glass that glows in the color of each lamp; the light points come from
## the extras `lichthoehe_m` / `ausleger_m` (median: both sides).
## Pure: loads the GLBs once and caches mesh + offsets.

## Edge length of the far rod (m), and how much thinner than the shaft it stays at least (m).
const ROD_WIDTH := 0.2
const ROD_INSET := 0.02
## GLB per lamp type, same index as LampLayout.Kind.
const GLB_PATHS: Array[String] = [
	"res://assets/models/strasse/strassenlaterne.glb",
	"res://assets/models/strasse/doppellaterne.glb",
	"res://assets/models/strasse/laterne_alt.glb",
	"res://assets/models/strasse/laterne_kasten.glb",
]
## Extra yaw for GLB poles: the arm points to local -Z (Blender +Y),
## our lamps point the arm at the roadway — hence 180° per renderer.
const GLB_YAW := PI
## Name part of the switchable light parts in the GLB.
const LAMP_PART: String = "lampe"
## Suffix of the coarse far part: it overlaps the pole and would show a second, slightly
## shifted lamp, so it is only a stage of the pole mesh ([method MeshLods.with_fern]).
const FERN_SUFFIX: String = "_fern"
## Height band (m) the shaft surface spans; its vertices below the band give the footprint.
const SHAFT_BAND := Vector2(0.5, 1.4)
## Name part of the bulb parts (bulb positions).
const BULB_PART: String = "licht_lampe"

static var _housing: Array[ArrayMesh] = []
static var _glass: Array[ArrayMesh] = []
static var _light_offsets: Array[Array] = []
static var _feet: Array[Rect2] = []
static var _tops: Array[float] = []
static var _loaded := false


## The flat pole mesh of type [kind] (LampLayout.Kind); surface
## materials stay on the mesh, hence no material_override.
static func housing_mesh(kind: int) -> ArrayMesh:
	_load()
	return _housing[kind]


## The glowing glass of type [param kind] in GLB root space, without vertex colors:
## the color comes from the instance.
static func glass_mesh(kind: int) -> ArrayMesh:
	_load()
	return _glass[kind]


## The light point offsets of the type relative to the GLB root: y = lichthoehe_m,
## z = -ausleger_m (or both sides for the median).
static func light_offsets(kind: int) -> Array[Vector3]:
	_load()
	return _light_offsets[kind]


## Footprint (xz, GLB root space) of the shaft of type [kind]: the pole does not
## stand at the GLB origin.
static func pole_foot(kind: int) -> Rect2:
	_load()
	return _feet[kind]


## Height (m) of the pole of type [kind] without its coarse stage, which includes the lamp.
static func pole_top(kind: int) -> float:
	_load()
	return _tops[kind]


## Placement of a GLB pole: the arm (local -Z) points to [facing]
## — that is, toward the roadway.
static func glb_placement(center: Vector3, facing: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing) * Basis.from_euler(Vector3(0.0, GLB_YAW, 0.0))
	return Transform3D(basis, center)


## Load the GLBs once, flatten the poles, light points from the extras.
static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for k: int in GLB_PATHS.size():
		_cache(k, GLB_PATHS[k])


## Cache one type: pole without lampe parts, light points from the extras.
static func _cache(_kind: int, glb: String) -> void:
	var inst: Node3D = load(glb).instantiate()
	var skip := PackedStringArray([FERN_SUFFIX])
	for part: Node in inst.find_children("*", "", true, false):
		if LAMP_PART in part.name:
			skip.append(part.name)
	var pole := GlbFlattener.flatten(inst, skip, true)
	_tops.append(pole.get_aabb().end.y)
	_housing.append(MeshLods.with_fern(inst, pole))
	_glass.append(_glass_of(inst))
	_feet.append(_shaft(inst, skip))
	var extra := GlbMeta.extras(inst)
	var height: float = float(extra.get("lichthoehe_m", 0.0))
	var offsets: Array[Vector3] = []
	if bool(extra.get("mittelstreifen", false)):
		# Median lamp without ausleger_m: the arm positions come
		# from the bulb parts, the height from lichthoehe_m.
		for part: Node in inst.find_children("*", "", true, false):
			if BULB_PART in part.name:
				var t := GlbFlattener.part_transform(inst, part.name).origin
				offsets.append(Vector3(t.x, height, t.z))
		offsets.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	else:
		var arm: float = float(extra.get("ausleger_m", 0.0))
		offsets.append(Vector3(0.0, height, -arm))
	_light_offsets.append(offsets)
	inst.free()


## All lampe parts of [param inst] as one surface; the baked shading of the
## model (vertex colors) would tint the light.
static func _glass_of(inst: Node3D) -> ArrayMesh:
	var tool := SurfaceTool.new()
	for part: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if LAMP_PART in part.name and not String(part.name).ends_with(FERN_SUFFIX):
			for s: int in part.mesh.get_surface_count():
				tool.append_from(part.mesh, s, GlbFlattener._relative(part, inst))
	var arrays := tool.commit_to_arrays()
	arrays[Mesh.ARRAY_COLOR] = null
	arrays[Mesh.ARRAY_TEX_UV] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Shaft footprint: bottom vertices (below [constant SHAFT_BAND].x) of the kept
## surface that spans the whole band (voxel faces have no vertices in between).
static func _shaft(inst: Node3D, skip: PackedStringArray) -> Rect2:
	var out := Rect2()
	var first := true
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if GlbFlattener._skipped(mi, inst, skip) or mi.mesh == null:
			continue
		var rel := GlbFlattener._relative(mi, inst)
		for s: int in mi.mesh.get_surface_count():
			var verts := PackedVector3Array()
			var low := INF
			var high := -INF
			for local: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var v := rel * local
				verts.append(v)
				low = minf(low, v.y)
				high = maxf(high, v.y)
			if low > SHAFT_BAND.x or high < SHAFT_BAND.y:
				continue
			for v: Vector3 in verts:
				if v.y < SHAFT_BAND.x:
					var q := Vector2(v.x, v.z)
					out = Rect2(q, Vector2.ZERO) if first else out.expand(q)
					first = false
	return out


## Plain rod for the distance, where only one or two pixels of a pole are visible: inside the
## GLB shaft ([method pole_foot]), which does not stand at the lamp origin; so rod and pole never
## show as two poles where near and far stage overlap.
static func far_rod(kind: int) -> Mesh:
	var top := pole_top(kind)
	var foot := pole_foot(kind)
	var width := minf(ROD_WIDTH, minf(foot.size.x, foot.size.y) - ROD_INSET)
	var box := BoxMesh.new()
	box.size = Vector3(width, top, width)
	var st := SurfaceTool.new()
	var center := foot.get_center()
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(center.x, top * 0.5, center.y)))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL_DARK
	st.set_material(mat)
	return st.commit()
