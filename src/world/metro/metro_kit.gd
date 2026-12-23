class_name MetroKit
extends RefCounted
## Models of the subway as few flat meshes, each loaded once. Neon is dimmed as in rooms
## ([InteriorLook]); the parts in the color of the line are painted per line.

const FOLDER := "res://assets/models/ubahn/%s.glb"
const MODULE := 16.0
## Material names with a role: color of the line, field for the station's name.
const LINE := "linie"
const SIGN := "schild_text"
const RAILS := "_gleis"
const FAR := "_fern"
const DOOR := "_tuer_"

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _panes: Dictionary[Color, ORMMaterial3D] = {}
static var _plain: StandardMaterial3D = null
static var _shapes: Dictionary[String, ConcavePolygonShape3D] = {}


## Station module ([param kind] `kopf` or `mittel`) with wall [param wall], without rails.
static func module(kind: String, wall: String, color: Color) -> ArrayMesh:
	var key := "%s/%s/%s" % [kind, wall, color.to_html()]
	if not _meshes.has(key):
		var root := Node3D.new()
		_load(root, "flach_" + kind, color)
		_load(root, "wand_%s_flach_%s" % [wall, kind], color)
		_drop(root, func(n: String) -> bool: return n.ends_with(RAILS))
		_meshes[key] = _flat(root)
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
		_plain.cull_mode = BaseMaterial3D.CULL_DISABLED
		_plain.roughness = 0.9
	return _plain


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


static func _flat(root: Node3D) -> ArrayMesh:
	var out := GlbFlattener.flatten(root, [], true)
	root.free()
	for i: int in out.get_surface_count():
		if is_same(out.surface_get_material(i), GlbFlattener.plain_material()):
			out.surface_set_material(i, plain())
	return out
