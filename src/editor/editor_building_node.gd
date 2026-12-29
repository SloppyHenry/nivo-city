@tool
class_name EditorBuildingNode
extends Node3D
## Editable building placement inside Godot's 3D viewport.
## Moves and rotates with Godot's native gizmos and serializes back to `karte.json`.

const PREVIEW_NODE := "_PreviewMesh"

## Catalog key `"group/model"` under `res://assets/models/`.
@export var model_key: String = "hochhaeuser/buero_glas":
	set(value):
		model_key = value.strip_edges()
		if Engine.is_editor_hint() and is_inside_tree():
			refresh_preview()

## Changes to the shop in this house, see [HouseKind]; empty = its standard.
@export var shop: Dictionary = {}


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	refresh_preview()


## Rebuilds the unowned 3D preview mesh from [BuildingAssets].
func refresh_preview() -> void:
	var old := get_node_or_null(PREVIEW_NODE)
	if old != null:
		remove_child(old)
		old.queue_free()
	if model_key.is_empty() or not BuildingAssets.exists(model_key):
		_add_fallback_marker()
		return
	var mesh := BuildingAssets.near_mesh(model_key)
	if mesh == null:
		_add_fallback_marker()
		return
	var mi := MeshInstance3D.new()
	mi.name = PREVIEW_NODE
	mi.mesh = mesh
	add_child(mi)


## Serializes this node to the `karte.json` `buildings_placed` entry format.
func to_entry() -> Dictionary:
	var entry := {
		"key": model_key,
		"x": snappedf(position.x, 0.01),
		"z": snappedf(position.z, 0.01),
		"rot": snappedf(rad_to_deg(rotation.y), 0.01),
	}
	if not shop.is_empty():
		entry[HouseKind.FIELD] = shop.duplicate(true)
	return entry


## Applies a `karte.json` `buildings_placed` entry to this node.
func apply_entry(entry: Dictionary) -> void:
	model_key = str(entry.get("key", ""))
	shop = BuildingOverrides.shop_of(entry).duplicate(true)
	position = Vector3(float(entry.get("x", 0.0)), 0.0, float(entry.get("z", 0.0)))
	rotation = Vector3(0.0, deg_to_rad(float(entry.get("rot", 0.0))), 0.0)


func _add_fallback_marker() -> void:
	var mi := MeshInstance3D.new()
	mi.name = PREVIEW_NODE
	var box := BoxMesh.new()
	box.size = Vector3(6.0, 12.0, 6.0)
	mi.mesh = box
	mi.position.y = 6.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NEON_PINK
	mat.emission_enabled = true
	mat.emission = NeonPalette.NEON_PINK
	mat.emission_energy_multiplier = 1.5
	mi.material_override = mat
	add_child(mi)
