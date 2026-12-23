extends "res://tests/test_case.gd"
## Block trees (`neonpixel-blockbaeume`): every form has both neon versions, neon counts as
## neon and not as a window, planted species exist and have a preview picture.

const DIR := "res://assets/models/baeume/"
const FORMS: Array[String] = [
	"plattenbaum",
	"wuerfelbaum",
	"schwungbaum",
	"kippbaum",
	"dachbaum",
	"turmbaum",
	"kapselbirke",
	"blockbirke",
	"blockkrone",
	"stufenbaum_breit",
	"stufenbaum_breit_luft",
	"stufenbaum_mittel",
	"stufenbaum_mittel_luft",
	"stufenbaum_schmal",
	"stufenbaum_schmal_luft",
	"palme_glatt_hoch",
	"palme_glatt_bogen",
	"palme_glatt_schwung",
	"palme_glatt_klein",
	"palme_fieder_hoch",
	"palme_fieder_bogen",
	"palme_fieder_gerade",
	"palme_fieder_mittel",
	"palme_fieder_klein",
	"palme_fieder_doppel",
]


func test_every_form_is_offered_with_picture() -> void:
	var keys := GreeneryCatalog.all_keys()
	for form: String in FORMS:
		for tone: String in ["gruen", "winter", "neon_laub", "neon_holz"]:
			var key := "baeume/%s_%s" % [form, tone]
			assert_true(keys.has(key), "%s im Katalog" % key)
			assert_true(CatalogThumbs.greenery(key) != null, "%s hat ein Vorschaubild" % key)


## Every tree in the game is a block tree: old models are neither planted nor offered, and old
## map keys lead to an existing successor in one step.
func test_only_block_trees_are_left() -> void:
	for old: String in TreeModels.REPLACED:
		var now := TreeModels.current(old)
		assert_eq(TreeModels.current(now), now, "%s in einem Schritt" % old)
		assert_true(not old.begins_with("baeume/") or BuildingAssets.exists(now), now)
	for key: String in GreeneryCatalog.tabs()["Bäume"]:
		assert_true(_is_block_tree(key), "%s ist ein Blockbaum" % key)


func test_streets_carry_neon() -> void:
	for key: String in StreetTreePlanner.TREES + [StreetTreePlanner.MEDIAN_TREE]:
		assert_true(key.contains("_neon_"), key)


func _is_block_tree(key: String) -> bool:
	for form: String in FORMS:
		if key.begins_with("baeume/%s_" % form):
			return true
	return false


func test_planted_species_exist() -> void:
	var trees: Array = StreetTreePlanner.TREES + ParkPlanner.TREES.keys()
	for key: String in trees + [StreetTreePlanner.MEDIAN_TREE] + GrowthBrush.SPECIES[0]:
		assert_true(BuildingAssets.exists(key) and _is_block_tree(key), key)
	for preset: String in GreeneryGenerator.PRESETS:
		for key: String in GreeneryGenerator.PRESETS[preset]["mix"]:
			assert_true(BuildingAssets.exists(key), "%s: %s" % [preset, key])


## [code]building_merged.gdshader[/code] flickers strengths up to 1.5 like windows.
func test_neon_is_stronger_than_a_window() -> void:
	for form: String in FORMS:
		for tone: String in ["neon_laub", "neon_holz"]:
			var root := (load(DIR + "%s_%s.glb" % [form, tone]) as PackedScene).instantiate()
			var lit := 0
			for node: Node in root.find_children("*", "MeshInstance3D", true, false):
				var mesh := (node as MeshInstance3D).mesh
				for s: int in mesh.get_surface_count():
					var mat := mesh.surface_get_material(s) as BaseMaterial3D
					if mat.emission_enabled:
						lit += 1
						assert_true(mat.emission_energy_multiplier > 1.5, "%s %s" % [form, tone])
			assert_true(lit > 0, "%s %s leuchtet" % [form, tone])
			root.free()
