class_name HomeEditorMarks
extends Node3D
## Marks in the room of the apartment editor: footprints on the grid (selection, valid,
## invalid), a glowing outline on selected pieces, short guide lines to what a piece snapped
## to, a measure label at the pointer, and the little bounce and dissolve of placed and
## sold pieces.

const OK := NeonPalette.NEON_CYAN
const BAD := NeonPalette.SIGNAL_RED
const PICKED := NeonPalette.NEON_PINK
const GUIDE := NeonPalette.SIGNAL_YELLOW

var _groups := {}
var _guides := MeshInstance3D.new()
var _label := Label3D.new()
var _outlined: Array[GeometryInstance3D] = []
var _outline_mat := StandardMaterial3D.new()


func _ready() -> void:
	name = "HomeEditorMarks"
	_guides.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guides.material_override = _line_mat(GUIDE, 0.95)
	add_child(_guides)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0016
	_label.font_size = 13
	_label.outline_size = 5
	_label.modulate = NeonPalette.MOON
	_label.outline_modulate = Color(NeonPalette.NIGHT_SKY, 0.9)
	_label.visible = false
	var f := UiFonts.sans_medium()
	if f != null:
		_label.font = f
	add_child(_label)
	_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	_outline_mat.grow = true
	_outline_mat.grow_amount = 0.018
	_outline_mat.albedo_color = PICKED


## Replaces the footprints of [param group]: each entry `[centre: Vector3, size: Vector3, Color]`.
func set_boxes(group: StringName, boxes: Array) -> void:
	var holder := _groups.get(group) as Node3D
	if holder == null:
		holder = Node3D.new()
		holder.name = str(group)
		add_child(holder)
		_groups[group] = holder
	for c: Node in holder.get_children():
		c.queue_free()
	for b: Array in boxes:
		holder.add_child(_box(b[0] as Vector3, b[1] as Vector3, b[2] as Color))


func clear_boxes(group: StringName) -> void:
	set_boxes(group, [])


## Footprint box of a piece: a flat plate under floor pieces, a thin plate on the wall
## for wall pieces, a plate on the floor below hung ones.
static func box_of(def: Dictionary, pos: Vector3, rot: int, wand: String, col: Color) -> Array:
	var half := HomeEditorSnap.half_size(def, rot)
	if wand.is_empty():
		var foot := HomeCeiling.foot(def, pos)
		return [foot + Vector3(0.0, 0.012, 0.0), Vector3(half.x * 2.0, 0.01, half.y * 2.0), col]
	var h := float(def.get("hoehe", 0.6))
	var along_x := wand == "-z" or wand == "+z"
	var w := float(def.get("breite", 0.8))
	var size := Vector3(w, h, 0.01) if along_x else Vector3(0.01, h, w)
	return [pos + Vector3(0.0, h * 0.5, 0.0), size, col]


func _box(c: Vector3, size: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _fill_mat(col)
	mi.position = c
	var edge := MeshInstance3D.new()
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge.mesh = _rect_lines(size)
	edge.material_override = _line_mat(col, 1.0)
	mi.add_child(edge)
	return mi


## Outline of the box faces facing up (floor) or sideways (wall plate).
static func _rect_lines(size: Vector3) -> ImmediateMesh:
	var im := ImmediateMesh.new()
	var h := size * 0.5
	var pts: Array[Vector3] = []
	if size.y < 0.05:
		pts = [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z)]
		pts.append(Vector3(-h.x, h.y, h.z))
	elif size.z < 0.05:
		pts = [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z)]
		pts.append(Vector3(-h.x, h.y, h.z))
	else:
		pts = [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z)]
		pts.append(Vector3(h.x, h.y, -h.z))
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p: Vector3 in pts + [pts[0]]:
		im.surface_add_vertex(p)
	im.surface_end()
	return im


## Guide lines `[[a: Vector3, b: Vector3], …]` (empty hides them).
func set_guides(lines: Array) -> void:
	var im := ImmediateMesh.new()
	if not lines.is_empty():
		im.surface_begin(Mesh.PRIMITIVE_LINES)
		for l: Array in lines:
			im.surface_add_vertex((l[0] as Vector3) + Vector3(0.0, 0.03, 0.0))
			im.surface_add_vertex((l[1] as Vector3) + Vector3(0.0, 0.03, 0.0))
		im.surface_end()
	_guides.mesh = im


## Text at a local point (wall length and price); "" hides it.
func set_label(text: String, at: Vector3, col: Color = NeonPalette.MOON) -> void:
	_label.visible = not text.is_empty()
	_label.text = text
	_label.position = at + Vector3(0.0, 0.35, 0.0)
	_label.modulate = col


## Glowing outline on the meshes of [param nodes] (replaces the last one).
func outline(nodes: Array[Node3D], col: Color = PICKED) -> void:
	clear_outline()
	_outline_mat.albedo_color = col
	for n: Node3D in nodes:
		for g: Node in n.find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if gi is MeshInstance3D and gi.material_overlay == null:
				gi.material_overlay = _outline_mat
				_outlined.append(gi)


func clear_outline() -> void:
	for gi: GeometryInstance3D in _outlined:
		if is_instance_valid(gi) and gi.material_overlay == _outline_mat:
			gi.material_overlay = null
	_outlined.clear()


## Short spring of a piece that was just set down.
static func bounce(node: Node3D) -> void:
	if node == null or not node.is_inside_tree():
		return
	node.scale = Vector3(1.08, 0.86, 1.08)
	var tw := node.create_tween()
	tw.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector3.ONE, 0.42)


## A copy of [param node] shrinks, rises and fades (the piece itself goes with the next state).
func dissolve(node: Node3D) -> void:
	if node == null or not node.is_inside_tree():
		return
	var ghost := node.duplicate(0) as Node3D
	add_child(ghost)
	ghost.global_transform = node.global_transform
	node.visible = false
	var tw := ghost.create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(ghost, "scale", Vector3(0.05, 0.05, 0.05), 0.32)
	tw.tween_property(ghost, "position:y", ghost.position.y + 0.4, 0.32)
	tw.chain().tween_callback(ghost.queue_free)


static func _fill_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(col, 0.22)
	m.no_depth_test = false
	return m


static func _line_mat(col: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col, alpha)
	m.no_depth_test = true
	return m
