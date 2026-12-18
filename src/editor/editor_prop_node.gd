@tool
class_name EditorPropNode
extends Node3D
## Editable street prop placement inside Godot's 3D viewport (`karte.json` `props`).

const PREVIEW_NODE := "_PropPreview"

@export_enum("ampel", "schild", "bank", "muelleimer", "poller", "hydrant", "haltestelle", "laterne")
var prop_type: String = "schild":
	set(value):
		prop_type = value
		if Engine.is_editor_hint() and is_inside_tree():
			refresh_preview()

@export var label_text: String = "":
	set(value):
		label_text = value
		if Engine.is_editor_hint() and is_inside_tree():
			refresh_preview()


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	refresh_preview()


## Rebuilds the unowned 3D visual preview and floating label.
func refresh_preview() -> void:
	var old := get_node_or_null(PREVIEW_NODE)
	if old != null:
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = PREVIEW_NODE
	add_child(holder)
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.3
	cyl.height = 4.0
	pillar.mesh = cyl
	pillar.position.y = 2.0
	var mat := StandardMaterial3D.new()
	var col := NeonPalette.NEON_CYAN if prop_type == "schild" else NeonPalette.NEON_YELLOW
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.0
	pillar.material_override = mat
	holder.add_child(pillar)
	var lbl := Label3D.new()
	lbl.text = prop_type.to_upper() if label_text.is_empty() else "%s: %s" % [prop_type, label_text]
	lbl.position.y = 4.6
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 48
	lbl.modulate = col
	holder.add_child(lbl)


## Serializes this prop to the `karte.json` `props` entry format.
func to_entry() -> Dictionary:
	var out: Dictionary = {
		"typ": prop_type,
		"x": snappedf(position.x, 0.01),
		"z": snappedf(position.z, 0.01),
		"rot": snappedf(rad_to_deg(rotation.y), 0.01),
	}
	if not label_text.is_empty():
		out["text"] = label_text
	return out


## Applies a `karte.json` `props` entry to this node.
func apply_entry(entry: Dictionary) -> void:
	prop_type = str(entry.get("typ", "schild"))
	label_text = str(entry.get("text", ""))
	position = Vector3(float(entry.get("x", 0.0)), 0.0, float(entry.get("z", 0.0)))
	rotation = Vector3(0.0, deg_to_rad(float(entry.get("rot", 0.0))), 0.0)
