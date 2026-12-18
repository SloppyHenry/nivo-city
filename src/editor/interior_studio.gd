@tool
class_name InteriorStudio
extends Node3D
## Editor workbench for inspecting enterable buildings and apartments from
## [InteriorCatalog] (`resources/interiors/innenraeume.json` & `gebaeude.json`).

const HOLDER := "_InteriorPreview"

@export var interior_key: String = "innen/wohnen/loft":
	set(v):
		interior_key = v.strip_edges()
		if is_inside_tree():
			rebuild()

@export var show_outer_shell: bool = false:
	set(v):
		show_outer_shell = v
		if is_inside_tree():
			rebuild()

@export var show_door_markers: bool = true:
	set(v):
		show_door_markers = v
		if is_inside_tree():
			rebuild()


func _ready() -> void:
	rebuild.call_deferred()


## Lists all keys from [InteriorCatalog] (handcrafted entries first).
static func available_keys() -> PackedStringArray:
	var cat := InteriorCatalog.load_file()
	var list: Array[String] = []
	for k: String in cat.keys():
		list.append(k)
	list.sort()
	return PackedStringArray(list)


## Loads and displays the interior GLB plus door markers from the catalog.
func rebuild() -> void:
	var old := get_node_or_null(HOLDER)
	if old != null:
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = HOLDER
	add_child(holder)
	var glb_path := BuildingAssets.path(interior_key)
	if interior_key.is_empty() or not ResourceLoader.exists(glb_path):
		_set_info("Innenraum nicht gefunden: %s" % interior_key)
		return
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return
	var root := packed.instantiate() as Node3D
	holder.add_child(root)
	PlayerCarModel.tame_lights(root)
	_filter_parts(root)
	var cat := InteriorCatalog.load_file()
	var entry := cat.entry(interior_key)
	if show_door_markers and entry.has("tueren"):
		_add_doors(holder, entry["tueren"] as Array)
	_set_info("%s (%s)" % [interior_key, str(entry.get("art", "glb"))])


func _filter_parts(root: Node3D) -> void:
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var n := String(gi.name)
		if n.ends_with("_fern") or n.ends_with(BuildingAssets.MITTE):
			gi.visible = false
		elif not show_outer_shell and n.ends_with("_aussen"):
			gi.visible = false


func _add_doors(holder: Node3D, doors: Array) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NEON_CYAN
	mat.emission_enabled = true
	mat.emission = NeonPalette.NEON_CYAN
	mat.emission_energy_multiplier = 2.0
	for d: Dictionary in doors:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.4, 2.0, 0.4)
		m.mesh = box
		m.material_override = mat
		var pos: Vector3 = d.get("pos", Vector3.ZERO) as Vector3
		m.position = pos + Vector3(0.0, 1.0, 0.0)
		holder.add_child(m)
		var lbl := Label3D.new()
		lbl.text = "TÜR: %s" % str(d.get("name", "tuer"))
		lbl.position = pos + Vector3(0.0, 2.5, 0.0)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 36
		lbl.modulate = NeonPalette.NEON_CYAN
		holder.add_child(lbl)


func _set_info(text: String) -> void:
	var lbl := get_node_or_null("InfoLabel") as Label3D
	if lbl != null:
		lbl.text = text
