class_name HomeEditorVisuals
extends Node3D
## In-room visuals of the furnishing editor: floor grid (G), the see-through preview of the
## piece being placed (cyan valid, red invalid), the wall being drawn, the editor lights,
## the marks ([HomeEditorMarks]) and the pulse rings of [BuildJuice].

const GRID_SHADER := preload("res://src/world/interiors/home_grid.gdshader")
const VALID := Color(NeonPalette.NEON_CYAN, 0.45)
const INVALID := Color(NeonPalette.SIGNAL_RED, 0.5)

var marks := HomeEditorMarks.new()
var _grid := MeshInstance3D.new()
var _ghost_holder := Node3D.new()
var _wall_preview := MeshInstance3D.new()
var _fill := DirectionalLight3D.new()
var _ghost_key := ""
var _valid_mat: StandardMaterial3D
var _invalid_mat: StandardMaterial3D
var _juice := BuildJuice.new()
var _deny := AudioStreamPlayer.new()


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
	add_child(marks)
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
	_deny.stream = load(SoundPaths.UI_CLICK) as AudioStream
	_deny.volume_db = SoundPaths.BUILD_DB
	_deny.pitch_scale = 0.55
	add_child(_deny)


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


## See-through preview of [param teil] at a local spot; red when [param ok] is false.
func show_ghost(teil: String, pos: Vector3, rot: int, ok: bool) -> void:
	if teil != _ghost_key:
		_drop_ghost()
		_ghost_key = teil
		var node := HomeFurnishing.instantiate_piece(teil)
		if node != null:
			_ghost_holder.add_child(node)
	_ghost_holder.position = HomeCeiling.node_pos(teil, pos)
	_ghost_holder.rotation.y = rot * PI * 0.5
	_ghost_holder.visible = true
	var mat := _valid_mat if ok else _invalid_mat
	for n: Node in _ghost_holder.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = mat


## Frees the preview piece; its meshes give the shared preview material back first
## (otherwise the renderer reports a missing material while they go).
func _drop_ghost() -> void:
	for n: Node in _ghost_holder.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = null
	for c: Node in _ghost_holder.get_children():
		c.queue_free()


func _exit_tree() -> void:
	_drop_ghost()


func hide_ghost() -> void:
	_ghost_holder.visible = false
	_wall_preview.visible = false
	marks.clear_boxes(&"ghost")
	marks.set_guides([])
	marks.set_label("", Vector3.ZERO)


## Wall being drawn from [param a] to [param b] (local x/z).
func show_wall_preview(a: Vector2, b: Vector2, height: float, ok: bool = true) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(maxf(absf(b.x - a.x), 0.16), height, maxf(absf(b.y - a.y), 0.16))
	_wall_preview.mesh = box
	_wall_preview.material_override = _valid_mat if ok else _invalid_mat
	_wall_preview.position = Vector3(
		(a.x + b.x) * 0.5, HomeEditorSnap.FLOOR_Y + height * 0.5, (a.y + b.y) * 0.5
	)
	_wall_preview.visible = true


func hide_wall_preview() -> void:
	_wall_preview.visible = false


func pulse(local_pos: Vector3, demolish: bool = false) -> void:
	var col := NeonPalette.NEON_PINK if demolish else NeonPalette.NEON_CYAN
	_juice.pulse(Vector2(local_pos.x, local_pos.z), col, 1.4, demolish)


## Short "no": the preview shakes and a low click sounds (nothing goes to the server).
func deny() -> void:
	_ghost_holder.position.x += 0.03
	var tw := _ghost_holder.create_tween()
	tw.tween_property(_ghost_holder, "position:x", _ghost_holder.position.x - 0.06, 0.05)
	tw.tween_property(_ghost_holder, "position:x", _ghost_holder.position.x - 0.03, 0.05)
	if is_inside_tree():
		_deny.play()
