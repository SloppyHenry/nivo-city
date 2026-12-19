@tool
extends EditorPlugin
## Godot EditorPlugin for Nivo City: adds the "Nivo City" dock and live-refreshes
## [NightEnvironment] and [AvatarStudio] whenever their resources change in the Inspector.

const DOCK_SCRIPT := preload("res://addons/nivo_editor/nivo_dock.gd")

var _dock: Control = null


func _enter_tree() -> void:
	_dock = DOCK_SCRIPT.new() as Control
	_dock.name = "Nivo City"
	_dock.call(&"setup", self)
	add_control_to_dock(DOCK_SLOT_LEFT_BR, _dock)
	var inspector := EditorInterface.get_inspector()
	if inspector != null and not inspector.property_edited.is_connected(_on_property_edited):
		inspector.property_edited.connect(_on_property_edited)
	if not scene_changed.is_connected(_on_scene_changed):
		scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	var inspector := EditorInterface.get_inspector()
	if inspector != null and inspector.property_edited.is_connected(_on_property_edited):
		inspector.property_edited.disconnect(_on_property_edited)
	if scene_changed.is_connected(_on_scene_changed):
		scene_changed.disconnect(_on_scene_changed)
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null


## Computes a ground point (y = 0) in front of the active 3D editor camera.
func camera_ground_point(distance: float = 35.0) -> Vector3:
	var vp := EditorInterface.get_editor_viewport_3d(0)
	if vp == null:
		return Vector3.ZERO
	var cam := vp.get_camera_3d()
	if cam == null:
		return Vector3.ZERO
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	if absf(fwd.y) > 0.05:
		var t := -origin.y / fwd.y
		if t > 2.0 and t < 300.0:
			var hit := origin + fwd * t
			return Vector3(hit.x, 0.0, hit.z)
	var fallback := origin + fwd * distance
	return Vector3(fallback.x, 0.0, fallback.z)


func _on_scene_changed(_scene_root: Node) -> void:
	if _dock != null:
		_dock.call(&"refresh_context")


func _on_property_edited(_property: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var env := _find_class(root, NightEnvironment) as NightEnvironment
	if env != null:
		env.refresh_look()
	var avatar := _find_class(root, AvatarStudio) as AvatarStudio
	if avatar != null:
		avatar.rebuild()


static func _find_class(node: Node, type_ref: Variant) -> Node:
	if is_instance_of(node, type_ref):
		return node
	for c: Node in node.get_children():
		var hit := _find_class(c, type_ref)
		if hit != null:
			return hit
	return null
