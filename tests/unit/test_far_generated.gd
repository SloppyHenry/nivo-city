extends "res://tests/test_case.gd"
## Erzeugte Fern-Stufen (`tools/fern/fern_bauen.gd`): vorhanden, eine Fläche je Modell
## (Draw Calls) und so groß wie das Nah-Modell.

const KEYS: PackedStringArray = [
	"altstadt/haus_hoch", "industrie/kuehlturm", "broadway/insel_spitze_c", "hochhaeuser/artdeco"
]


func test_generated_far_meshes_are_used_and_single_surface() -> void:
	for key: String in KEYS:
		assert_true(ResourceLoader.exists(FarMatch.generated(key)), "fehlt: " + key)
		var far := BuildingAssets.far_mesh(key) as ArrayMesh
		assert_eq(far.get_surface_count(), 1, key + ": eine Fläche")
		var near := BuildingAssets.near_mesh(key).get_aabb()
		var gap := (far.get_aabb().size - near.size).abs()
		assert_true(gap[gap.max_axis_index()] < 4.0, "%s: Größe weicht ab um %s" % [key, gap])


func test_every_file_belongs_to_a_model() -> void:
	var known := {}
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			if f.ends_with(".glb"):
				known[FarMatch.generated(dir + "/" + f.trim_suffix(".glb"))] = true
	var files := DirAccess.get_files_at(FarMatch.GENERATED)
	assert_true(files.size() > 100, "nur %d Dateien" % files.size())
	for f: String in files:
		assert_true(known.has(FarMatch.GENERATED + f), "ohne Modell: " + f)
