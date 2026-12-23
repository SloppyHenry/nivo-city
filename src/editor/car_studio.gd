@tool
class_name CarStudio
extends Node3D
## Editor showroom for inspecting any vehicle GLB from `assets/models/fahrzeuge/`:
## switch models, paint color, far LOD and brake lights live in the Inspector.

const HOLDER := "_CarPreview"

@export var vehicle_type: StringName = VehicleModels.PLAYER_TYPE:
	set(v):
		vehicle_type = v
		if is_inside_tree():
			rebuild()

@export var paint_color: Color = NeonPalette.NEON_CYAN:
	set(v):
		paint_color = v
		if is_inside_tree():
			rebuild()

@export var show_far_lod: bool = false:
	set(v):
		show_far_lod = v
		if is_inside_tree():
			rebuild()

@export var show_brake_light: bool = false:
	set(v):
		show_brake_light = v
		if is_inside_tree():
			rebuild()


func _ready() -> void:
	rebuild.call_deferred()


## Lists all available vehicle GLB names under `res://assets/models/fahrzeuge/`.
static func available_vehicles() -> PackedStringArray:
	var out: Array[String] = []
	var dir := "res://assets/models/fahrzeuge"
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			var clean := f.trim_suffix(".import")
			if clean.ends_with(".glb"):
				var id := clean.trim_suffix(".glb")
				if not out.has(id):
					out.append(id)
	out.sort()
	return PackedStringArray(out)


## Rebuilds the displayed vehicle model and updates its paint and info label.
func rebuild() -> void:
	var old := get_node_or_null(HOLDER)
	if old != null:
		remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = HOLDER
	add_child(holder)
	var glb_path := VehicleModels.PATH % String(vehicle_type)
	if not ResourceLoader.exists(glb_path):
		_set_info("Unbekanntes Fahrzeug: %s" % String(vehicle_type))
		return
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return
	var scene := packed.instantiate() as Node3D
	scene.rotation.y = PI
	holder.add_child(scene)
	PlayerCarModel.tame_lights(scene)
	_apply_paint(scene, VehicleModels.light_roles(scene))
	_toggle_parts(scene)
	var m := VehicleModels.model(vehicle_type)
	if m != null:
		_set_info(
			"%s · %.1f × %.1f × %.1f m" % [String(vehicle_type), m.laenge_m, m.breite_m, m.hoehe_m]
		)
	else:
		_set_info(String(vehicle_type))


func _apply_paint(scene: Node3D, roles: Dictionary) -> void:
	var done: Dictionary = {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or str(roles.get(mat.resource_name, "")) != "lack":
				continue
			if not done.has(mat):
				var copy := mat.duplicate() as StandardMaterial3D
				copy.albedo_color = paint_color
				done[mat] = copy
			mi.set_surface_override_material(s, done[mat])


func _toggle_parts(scene: Node3D) -> void:
	for far: Node in scene.find_children("*_fern", "MeshInstance3D", true, false):
		(far as Node3D).visible = show_far_lod
	for brake: Node in scene.find_children("*_bremslicht", "MeshInstance3D", true, false):
		(brake as Node3D).visible = show_brake_light


func _set_info(text: String) -> void:
	var lbl := get_node_or_null("InfoLabel") as Label3D
	if lbl != null:
		lbl.text = text
