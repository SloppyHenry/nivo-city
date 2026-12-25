extends "res://tests/test_case.gd"
## Generated far stages (`tools/fern/fern_bauen.gd`): present, one surface per model
## (draw calls) and as large as the near model.

const KEYS: PackedStringArray = [
	"altstadt/haus_hoch", "industrie/kuehlturm", "broadway/insel_spitze_c", "hochhaeuser/artdeco"
]

## Share of the house a far stage has along every axis. A gap counts from [constant MISSING] or
## [constant EXCESS] (m) on: the table leaves out canopies and eaves (up to 2.6 m), and thin
## things like billboards are thicker from afar. Width of the picture (px).
const LEAST := 0.7
const MOST := 1.3
const MISSING := 1.1
const EXCESS := 3.0
const WIDTH := 512
## Known to be incomplete from afar: the rotor, the fences and baskets of the yard.
const INCOMPLETE: PackedStringArray = ["arbeit/windkraftanlage", "justiz/gefaengnis_hof_sport"]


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


## Every far stage is as large as its house (from the table of models, no GLB is loaded) and
## its picture is as fine as that of the others: a tool started without the autoloads once made
## stages of half the size.
func test_every_far_stage_is_as_large_as_its_house() -> void:
	var seen := 0
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			var key := dir + "/" + f.trim_suffix(".glb")
			if not f.ends_with(".glb") or not ResourceLoader.exists(FarMatch.generated(key)):
				continue
			seen += 1
			var far := load(FarMatch.generated(key)) as ArrayMesh
			if not INCOMPLETE.has(key):
				_assert_size(key, far.get_aabb().size, BuildingAssets.aabb(key).size)
			var mat := far.surface_get_material(0) as ShaderMaterial
			var picture: Texture2D = mat.get_shader_parameter("albedo_tex") if mat != null else null
			assert_true(picture == null or picture.get_width() >= WIDTH, "%s: coarse picture" % key)
	assert_true(seen > 100, "only %d far stages" % seen)


func _assert_size(key: String, far: Vector3, house: Vector3) -> void:
	for axis: int in 3:
		var share := far[axis] / house[axis]
		var gap := far[axis] - house[axis]
		var small := share < LEAST and gap < -MISSING
		var large := share > MOST and gap > EXCESS
		assert_true(not small and not large, "%s: far %s, house %s" % [key, far, house])


## Windows glow, whole walls don't: neither a fully lit facade nor a dark one.
func test_far_facades_glow_only_at_windows() -> void:
	for key: String in ["hochhaeuser/mt_stufe", "stadtbauten/gruenderzeit"]:
		var mat := (BuildingAssets.far_mesh(key) as ArrayMesh).surface_get_material(0)
		var tex: Texture2D = (mat as ShaderMaterial).get_shader_parameter("emission_tex")
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		img.resize(64, 64, Image.INTERPOLATE_BILINEAR)
		var sum := 0.0
		for i: int in 64 * 64:
			sum += img.get_pixel(i % 64, i / 64).get_luminance()
		var mean := sum / (64.0 * 64.0)
		assert_true(mean > 0.01 and mean < 0.5, "%s: Leuchten im Mittel %.3f" % [key, mean])
