extends "res://tests/test_case.gd"
## Tests for AssetTheme/AssetSchemes: a scheme recolors the role materials,
## the material per (material, color) is shared, "original" resets,
## apply_seeded is stable per seed.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const NEON_MAT := "vx_neon_22e7ff"


## 7 building + 6 season schemes; "original" is empty.
func test_scheme_counts() -> void:
	assert_eq(AssetSchemes.BUILDING_SCHEMES.size(), 7, "7 Gebäudeschemata")
	assert_eq(AssetSchemes.SEASON_SCHEMES.size(), 6, "6 Saisonschemata")
	assert_eq(AssetSchemes.by_name("original").size(), 0, "original = leer")
	assert_eq(AssetSchemes.by_name("gibts_nicht").size(), 0, "unbekannt = leer")


## cyberpink recolors the neon_akzent role (vx_neon_22e7ff) to NEON_CYAN.
func test_apply_tints_role() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	AssetTheme.apply(inst, AssetSchemes.by_name("cyberpink"))
	var override := _override_of(inst, NEON_MAT)
	assert_true(override != null, "Override gesetzt")
	var bm := override as BaseMaterial3D
	assert_almost_eq(bm.albedo_color.r, NeonPalette.NEON_CYAN.r, 0.001, "Neonfarbe r")
	assert_almost_eq(bm.albedo_color.g, NeonPalette.NEON_CYAN.g, 0.001, "Neonfarbe g")
	inst.free()


## Same scheme on two instances: the same material object (shared cache).
func test_same_material_shared() -> void:
	var a: Node3D = load(AMPEL).instantiate()
	var b: Node3D = load(AMPEL).instantiate()
	var scheme := AssetSchemes.by_name("gold")
	AssetTheme.apply(a, scheme)
	AssetTheme.apply(b, scheme)
	assert_true(_override_of(a, NEON_MAT) == _override_of(b, NEON_MAT), "geteiltes Material")
	a.free()
	b.free()


## "original" resets the overrides.
func test_original_resets() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	AssetTheme.apply_named(inst, "eisblau")
	assert_true(_override_of(inst, NEON_MAT) != null, "Override nach Schema")
	AssetTheme.apply_named(inst, "original")
	assert_true(_override_of(inst, NEON_MAT) == null, "Override nach original weg")
	inst.free()


## apply_seeded: same seed -> same scheme, name from the list.
func test_apply_seeded_deterministic() -> void:
	var a: Node3D = load(AMPEL).instantiate()
	var b: Node3D = load(AMPEL).instantiate()
	var name_a := AssetTheme.apply_seeded(a, 42)
	var name_b := AssetTheme.apply_seeded(b, 42)
	assert_eq(name_a, name_b, "gleicher seed = gleiches Schema")
	assert_true(AssetSchemes.names().has(name_a), "Name in der Liste")
	a.free()
	b.free()


## The override material of the surface with base material [mat_name]; null if none.
func _override_of(root: Node3D, mat_name: String) -> Material:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base: Material = mi.mesh.surface_get_material(s)
			if base != null and base.resource_name == mat_name:
				return mi.get_surface_override_material(s)
	return null
