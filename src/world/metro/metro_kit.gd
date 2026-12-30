class_name MetroKit
extends RefCounted
## Models of the subway as few flat meshes, each loaded once. Neon is dimmed as in rooms
## ([InteriorLook]); the parts in the color of the line are painted per line.

const FOLDER := "res://assets/models/ubahn/%s.glb"
const MODULE := 16.0
## Nothing of a station reaches higher than this above the rail (m). Its top is level, while the
## street 5.95 m above the rail may slope: a higher roof would show through it.
const TOP := 5.5
## Material names with a role: color of the line, field for the station's name.
const LINE := "linie"
## Neon in the color of the line, for the street.
const LINE_NEON := "linie_licht"
const SIGN := "schild_text"
const RAILS := "_gleis"
## Pillars between the tracks: these materials within this distance of the axis (m).
const PILLARS: Array[String] = ["vx_4c4a54", "vx_3a3842", "vx_5a5862"]
const PILLAR_HALF := 0.52
const FAR := "_fern"
const DOOR := "_tuer_"
## Poles, rails and straps of a car: no collision, and they fade right in front of the camera.
const GRIPS := "_griffe"
## Distance to the camera at which they begin to show and are solid (m).
const GRIPS_FADE := Vector2(0.4, 0.75)

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _panes: Dictionary[Color, ORMMaterial3D] = {}
static var _plain: StandardMaterial3D = null
static var _grips: StandardMaterial3D = null
static var _shapes: Dictionary[String, ConcavePolygonShape3D] = {}


## Station module ([param kind] `kopf` or `mittel`) with wall [param wall], without rails
## and pillars: those come from Rust with the tiles of the tunnels.
static func module(kind: String, wall: String, color: Color) -> ArrayMesh:
	var key := "%s/%s/%s" % [kind, wall, color.to_html()]
	if not _meshes.has(key):
		var root := Node3D.new()
		_load(root, "flach_" + kind, color)
		_load(root, "wand_%s_flach_%s" % [wall, kind], color)
		_drop(root, func(n: String) -> bool: return n.ends_with(RAILS))
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			mi.mesh = _without_pillars(mi.mesh)
		_meshes[key] = _below(_flat(root), TOP)
	return _meshes[key]


## Whole model [param file]; with [param part] only the parts whose name contains it, with
## [param without] none of those.
static func mesh(
	file: String, color := Color.WHITE, part := "", without: Array[String] = []
) -> ArrayMesh:
	var key := "%s/%s/%s/%s" % [file, color.to_html(), part, ",".join(without)]
	if not _meshes.has(key):
		var root := Node3D.new()
		_load(root, file, color)
		_drop(
			root,
			func(n: String) -> bool:
				return (
					(not part.is_empty() and not n.contains(part))
					or without.any(func(w: String) -> bool: return n.contains(w))
				)
		)
		_meshes[key] = _flat(root)
	return _meshes[key]


## Leaves [param leaf] (`a` slides to +z, `b` to -z) of all doors on [param side] (`l`, `r`).
static func door_leaves(file: String, side: String, leaf: String, color: Color) -> ArrayMesh:
	var key := "%s/door/%s/%s/%s" % [file, side, leaf, color.to_html()]
	if not _meshes.has(key):
		var root := Node3D.new()
		_load(root, file, color)
		_drop(
			root,
			func(n: String) -> bool:
				return not (n.contains(DOOR + side) and n.ends_with("_" + leaf))
		)
		_meshes[key] = _flat(root)
	return _meshes[key]


## Triangle collision of [param from], shared by all places that use it.
static func shape(from: ArrayMesh) -> ConcavePolygonShape3D:
	var key := str(from.get_instance_id())
	if not _shapes.has(key):
		_shapes[key] = InteriorCollision.shape(from.get_faces())
	return _shapes[key]


## Clear pane. Not a StandardMaterial3D: [GlbFlattener] would merge that into the solid parts.
static func _glass(color: Color) -> ORMMaterial3D:
	if not _panes.has(color):
		var out := ORMMaterial3D.new()
		out.albedo_color = Color(color, minf(color.a, InteriorLook.GLASS_ALPHA))
		out.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		out.cull_mode = BaseMaterial3D.CULL_DISABLED
		out.roughness = 0.1
		_panes[color] = out
	return _panes[color]


## Material of the merged surfaces: like above the ground, but no snow falls here.
static func plain() -> StandardMaterial3D:
	if _plain == null:
		_plain = StandardMaterial3D.new()
		_plain.vertex_color_use_as_albedo = true
		_plain.cull_mode = BaseMaterial3D.CULL_BACK
		_plain.roughness = 0.9
	return _plain


## Material of the parts in [constant GRIPS]: never a cut pole across the picture.
static func grips() -> StandardMaterial3D:
	if _grips == null:
		_grips = plain().duplicate() as StandardMaterial3D
		_grips.roughness = 0.45
		_grips.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		_grips.distance_fade_min_distance = GRIPS_FADE.x
		_grips.distance_fade_max_distance = GRIPS_FADE.y
	return _grips


## Whole model [param file] for the street, where snow settles on it.
static func outdoor(file: String, color: Color) -> ArrayMesh:
	var key := "%s/%s/street" % [file, color.to_html()]
	if not _meshes.has(key):
		var out := mesh(file, color, "", [FAR]).duplicate() as ArrayMesh
		for i: int in out.get_surface_count():
			if is_same(out.surface_get_material(i), plain()):
				out.surface_set_material(i, GlbFlattener.plain_material())
		_meshes[key] = out
	return _meshes[key]


## Forgets all meshes (tests).
static func clear() -> void:
	_meshes.clear()
	_shapes.clear()


static func _load(root: Node3D, file: String, color: Color) -> void:
	var scene := load(FOLDER % file) as PackedScene
	if scene == null:
		push_error("MetroKit: %s fehlt" % file)
		return
	var node := scene.instantiate() as Node3D
	root.add_child(node)
	var all := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		all.append(node)
	for mi: MeshInstance3D in all:
		_paint(mi, color)


## Own materials: line color, dimmed neon.
static func _paint(mi: MeshInstance3D, color: Color) -> void:
	var copy: ArrayMesh = null
	for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
		var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
		if mat == null:
			continue
		var own := InteriorLook.inside_material(mat)
		if mat.resource_name == LINE:
			own = mat.duplicate() as StandardMaterial3D
			own.albedo_color = color.darkened(0.25)
		elif mat.resource_name == LINE_NEON:
			own = mat.duplicate() as StandardMaterial3D
			own.albedo_color = color
			own.emission = color
			own.emission_energy_multiplier = InteriorLook.NEON_INSIDE
		var pane: Material = own
		if own.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			pane = _glass(own.albedo_color)
		if pane == mat:
			continue
		if copy == null:
			copy = mi.mesh.duplicate() as ArrayMesh
		copy.surface_set_material(s, pane)
	if copy != null:
		mi.mesh = copy


## Removes the meshes of all nodes whose name fits [param rule]; children stay.
static func _drop(root: Node3D, rule: Callable) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if rule.call(String(mi.name)):
			mi.mesh = ArrayMesh.new()


static func _without_pillars(from: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i: int in from.get_surface_count():
		var arrays := from.surface_get_arrays(i)
		var mat := from.surface_get_material(i)
		if mat != null and mat.resource_name in PILLARS:
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for k: int in range(0, index.size(), 3):
				var part := index.slice(k, k + 3)
				if Array(part).any(func(n: int) -> bool: return absf(points[n].x) > PILLAR_HALF):
					kept.append_array(part)
			if kept.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


## [param from] with everything above [param top] pressed down to it.
static func _below(from: ArrayMesh, top: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i: int in from.get_surface_count():
		var arrays := from.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for k: int in points.size():
			points[k].y = minf(points[k].y, top)
		arrays[Mesh.ARRAY_VERTEX] = points
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(i, from.surface_get_material(i))
	return out


static func _flat(root: Node3D) -> ArrayMesh:
	var out := GlbFlattener.flatten(root, [], true)
	root.free()
	for i: int in out.get_surface_count():
		if is_same(out.surface_get_material(i), GlbFlattener.plain_material()):
			out.surface_set_material(i, plain())
	return out
