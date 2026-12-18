@tool
class_name AssetGallery
extends Node3D
## Editor showroom laying out all GLB models of a category under `assets/models/`
## in a neat 3D grid with name labels so you can visually browse every asset.

const HOLDER := "_GalleryGrid"

@export var category: String = "hochhaeuser":
	set(v):
		category = v.strip_edges()
		if is_inside_tree():
			rebuild()

@export_range(6.0, 60.0, 2.0) var grid_spacing: float = 24.0:
	set(v):
		grid_spacing = v
		if is_inside_tree():
			rebuild()

@export_range(1, 120, 1) var max_models: int = 36:
	set(v):
		max_models = v
		if is_inside_tree():
			rebuild()

@export var show_labels: bool = true:
	set(v):
		show_labels = v
		if is_inside_tree():
			rebuild()


func _ready() -> void:
	rebuild.call_deferred()


## Lists all non-figure asset folders under `res://assets/models/`.
static func available_categories() -> PackedStringArray:
	var out: Array[String] = []
	for dir_name: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		if not BuildingAssets.is_figure_group(dir_name):
			out.append(dir_name)
	out.sort()
	return PackedStringArray(out)


## Rebuilds the 3D showroom grid for [member category].
func rebuild() -> void:
	var old := get_node_or_null(HOLDER)
	if old != null:
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = HOLDER
	add_child(holder)
	var keys := _scan_category(category)
	var shown := mini(keys.size(), max_models)
	var cols := maxi(1, ceili(sqrt(float(shown))))
	for i: int in shown:
		var key := keys[i]
		var col := i % cols
		var row := i / cols
		var pos := Vector3(
			(float(col) - float(cols - 1) * 0.5) * grid_spacing,
			0.0,
			float(row) * grid_spacing
		)
		_spawn_item(holder, key, pos)


func _spawn_item(holder: Node3D, key: String, pos: Vector3) -> void:
	var slot := Node3D.new()
	slot.name = key.get_file()
	slot.position = pos
	holder.add_child(slot)
	var mesh := BuildingAssets.near_mesh(key)
	var top_y := 4.0
	if mesh != null:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		slot.add_child(mi)
		top_y = maxf(2.5, mesh.get_aabb().end.y + 1.5)
	if show_labels:
		var lbl := Label3D.new()
		lbl.text = key
		lbl.position = Vector3(0.0, top_y, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 44
		lbl.modulate = NeonPalette.NEON_CYAN
		slot.add_child(lbl)


static func _scan_category(cat: String) -> Array[String]:
	var out: Array[String] = []
	var folder := BuildingAssets.MODELS_DIR.path_join(cat)
	if not DirAccess.dir_exists_absolute(folder):
		return out
	for f: String in DirAccess.get_files_at(folder):
		var clean := f.trim_suffix(".import")
		if clean.ends_with(".glb"):
			var key := "%s/%s" % [cat, clean.trim_suffix(".glb")]
			if not out.has(key):
				out.append(key)
	out.sort()
	return out
