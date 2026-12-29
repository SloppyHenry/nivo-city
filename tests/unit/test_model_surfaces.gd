extends "res://tests/test_case.gd"
## Walls, floors and ceilings of the models (`vx_flaeche_*`): each one has its material and pictures in
## the game, and the model's import settings point at that material (tools/dev/labels.py).

const MODELS := "res://assets/models"
const PREFIX := "vx_flaeche_"
const MATERIAL := "res://assets/materials/surfaces/%s.tres"
const PICTURES: Array[String] = [
	"res://assets/textures/surfaces/%s_albedo.webp", "res://assets/textures/surfaces/%s_normal.png"
]
const HOTELS := "res://assets/models/bahnhofsviertel/%s.glb"


func test_every_surface_of_a_model_is_in_the_game() -> void:
	var seen := {}
	var problems: Array[String] = []
	for glb: String in _models(MODELS):
		var names := _surfaces(glb)
		if names.is_empty():
			continue
		var settings := FileAccess.get_file_as_string(glb + ".import")
		for surface: String in names:
			if not seen.has(surface):
				seen[surface] = true
				for file: String in [MATERIAL] + PICTURES:
					if not ResourceLoader.exists(file % surface):
						problems.append("%s missing (%s)" % [file % surface, glb])
			if not settings.contains('"%s"' % (MATERIAL % surface)):
				problems.append("%s: %s not linked" % [glb.trim_prefix(MODELS), surface])
	assert_true(seen.size() > 100, "%d surfaces found" % seen.size())
	assert_true(problems.is_empty(), "\n".join(problems))


func test_the_hotels_show_their_wallpaper() -> void:
	for hotel: String in ["hotel_komet", "hotel_orbit"]:
		var node := (load(HOTELS % hotel) as PackedScene).instantiate()
		var wanted := {
			hotel.replace("hotel_", "hotel_tapete_"): false, "hotel_teppich_petrol": false
		}
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for s: int in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
				var surface := mat.resource_name.trim_prefix(PREFIX) if mat != null else ""
				if wanted.has(surface):
					wanted[surface] = mat == load(MATERIAL % surface) and mat.albedo_texture != null
		assert_false(wanted.values().has(false), "%s: %s" % [hotel, wanted])
		node.free()


func _models(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".glb"):
			out.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		out.append_array(_models(dir.path_join(sub)))
	return out


## The surfaces named by the materials of [param glb]; reads only its JSON part.
func _surfaces(glb: String) -> Array[String]:
	var out: Array[String] = []
	var f := FileAccess.open(glb, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "glTF":
		return out
	f.seek(12)
	var length := f.get_32()
	f.seek(20)
	var data: Dictionary = JSON.parse_string(f.get_buffer(length).get_string_from_utf8())
	for mat: Dictionary in data.get("materials", []):
		var title: String = mat.get("name", "")
		if title.begins_with(PREFIX):
			out.append(title.trim_prefix(PREFIX))
	return out
