class_name HomeEditorVisuals
extends Node3D
## In-room visuals for the furnishing editor:
## floor grid overlay (toggleable with G), cyan/red ghost preview, 3-axis gizmo arrows
## on the active piece, and subtle Neon placement pulse.

const GRID_SHADER := preload("res://src/world/interiors/home_grid.gdshader")
const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)

var _grid := MeshInstance3D.new()
var _ghost_holder := Node3D.new()
var _wall_preview := MeshInstance3D.new()
var _gizmo := Node3D.new()
var _fill := DirectionalLight3D.new()
var _ghost_key := ""
var _valid_mat: StandardMaterial3D
var _invalid_mat: StandardMaterial3D
var _juice := BuildJuice.new()


func _ready() -> void:
	name = "HomeEditorVisuals"
	_valid_mat = RoadProvisional._ghost_material(VALID)
	_invalid_mat = RoadProvisional._ghost_material(INVALID)
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid)
	add_child(_ghost_holder)
	_wall_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall_preview.material_override = _valid_mat
	_wall_preview.visible = false
	add_child(_wall_preview)
	_build_gizmo()
	add_child(_gizmo)
	_gizmo.visible = false
	_fill.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	_fill.light_energy = 1.35
	_fill.light_color = NeonPalette.MOON
	add_child(_fill)
	var overhead := OmniLight3D.new()
	overhead.position = Vector3(0.0, 4.5, 0.0)
	overhead.light_energy = 1.4
	overhead.omni_range = 16.0
	overhead.light_color = NeonPalette.LAMP_WARM
	add_child(overhead)
	add_child(_juice)


func configure_grid(room_size: Vector2, floor_y: float) -> void:
	var quad := PlaneMesh.new()
	quad.size = room_size
	_grid.mesh = quad
	_grid.position = Vector3(0.0, floor_y + 0.02, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = GRID_SHADER
	mat.set_shader_parameter("grid_color", NeonPalette.NEON_CYAN)
	mat.set_shader_parameter("room_size", room_size)
	mat.set_shader_parameter("alpha_scale", 0.52)
	_grid.material_override = mat


func set_grid_visible(on: bool) -> void:
	_grid.visible = on


func show_ghost(teil: String, pos: Vector3, rot: int, ok: bool, show_axes: bool = true) -> void:
	if teil != _ghost_key:
		for c: Node in _ghost_holder.get_children():
			c.queue_free()
		_ghost_key = teil
		var node := HomeFurnishing.instantiate_piece(teil)
		if node != null:
			_ghost_holder.add_child(node)
	_ghost_holder.position = pos
	_ghost_holder.rotation.y = rot * PI * 0.5
	_ghost_holder.visible = true
	var mat := _valid_mat if ok else _invalid_mat
	for n: Node in _ghost_holder.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = mat
	_gizmo.visible = show_axes
	_gizmo.position = pos + Vector3(0.0, 0.35, 0.0)


func hide_ghost() -> void:
	_ghost_holder.visible = false
	_gizmo.visible = false
	_wall_preview.visible = false


func show_wall_preview(a: Vector2, b: Vector2, room_h: float, ratio: float = 1.0) -> void:
	var h := room_h * clampf(ratio, 0.1, 1.0)
	var box := BoxMesh.new()
	box.size = Vector3(maxf(absf(b.x - a.x), 0.16), h, maxf(absf(b.y - a.y), 0.16))
	_wall_preview.mesh = box
	_wall_preview.position = Vector3(
		(a.x + b.x) * 0.5, HomeEditorSnap.FLOOR_Y + h * 0.5, (a.y + b.y) * 0.5
	)
	_wall_preview.visible = true


func show_selection(pos: Vector3, height: float) -> void:
	_gizmo.visible = true
	_gizmo.position = pos + Vector3(0.0, height * 0.5, 0.0)


func pulse(local_pos: Vector3, demolish: bool = false) -> void:
	var col := NeonPalette.NEON_PINK if demolish else NeonPalette.NEON_CYAN
	_juice.pulse(Vector2(local_pos.x, local_pos.z), col, 1.4, demolish)


func _build_gizmo() -> void:
	_gizmo.name = "Gizmo"
	_add_arrow(Vector3.RIGHT, NeonPalette.SIGNAL_RED)
	_add_arrow(Vector3.UP, NeonPalette.NEON_GREEN)
	_add_arrow(Vector3.BACK, NeonPalette.NEON_CYAN)


func _add_arrow(dir: Vector3, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.no_depth_test = true
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = 0.55
	shaft.mesh = cyl
	shaft.material_override = mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.06
	cone.height = 0.16
	tip.mesh = cone
	tip.material_override = mat
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pivot := Node3D.new()
	shaft.position = Vector3(0.0, 0.275, 0.0)
	tip.position = Vector3(0.0, 0.62, 0.0)
	pivot.add_child(shaft)
	pivot.add_child(tip)
	if dir == Vector3.RIGHT:
		pivot.rotation.z = -PI * 0.5
	elif dir == Vector3.BACK:
		pivot.rotation.x = PI * 0.5
	_gizmo.add_child(pivot)
