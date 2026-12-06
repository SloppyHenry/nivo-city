extends "res://tests/test_case.gd"
## Tests for GlbFlattener: merging all mesh parts relative to the
## root, one surface per material, skip parts stay out.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const POLLER := "res://assets/models/strasse/poller.glb"
const LICHT_SKIP: PackedStringArray = [
	"licht_rot", "licht_gelb", "licht_gruen", "licht2_rot", "licht2_gelb", "licht2_gruen", "taster"
]


## All parts without skip: vertex count = sum of all surfaces.
func test_flatten_sums_all_meshes() -> void:
	var inst: Node3D = load(POLLER).instantiate()
	var flat := GlbFlattener.flatten(inst, PackedStringArray())
	var expected := 0
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		for s: int in mi.mesh.get_surface_count():
			expected += mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
	assert_eq(flat.get_surface_count() > 0, true, "mindestens eine Oberfläche")
	assert_eq(_vertex_count(flat), expected, "Eckpunkte = Summe der Teile")
	inst.free()


## With skip the traffic light's light parts stay out: fewer vertices,
## surface count = distinct materials of the remaining parts.
func test_flatten_skips_parts() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	var full := GlbFlattener.flatten(inst, PackedStringArray())
	var ohne := GlbFlattener.flatten(inst, LICHT_SKIP)
	assert_true(_vertex_count(ohne) < _vertex_count(full), "weniger Eckpunkte ohne Lichtteile")
	var materials := {}
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		if GlbFlattener._skipped(mi, inst, LICHT_SKIP):
			continue
		for s: int in mi.mesh.get_surface_count():
			materials[mi.mesh.surface_get_material(s)] = true
	assert_eq(ohne.get_surface_count(), materials.size(), "eine Oberfläche je Material")
	inst.free()


## part_transform returns the part's local transform relative to the root.
func test_part_transform() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	var part := GlbMeta.find_part(inst, "licht_rot")
	assert_true(part != null, "Teil gefunden")
	var t := GlbFlattener.part_transform(inst, "licht_rot")
	assert_eq(t, GlbFlattener._relative(part, inst), "relativ zum Root")
	assert_eq(
		GlbFlattener.part_transform(inst, "gibts_nicht"), Transform3D.IDENTITY, "fehlt = identity"
	)
	inst.free()


## Merge mode: non-emissive materials end up in one
## surface with vertex color, emissive ones keep theirs — fewer draw calls.
func test_flatten_merge_plain() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	var plain := GlbFlattener.flatten(inst, PackedStringArray(), true)
	var full := GlbFlattener.flatten(inst, PackedStringArray())
	assert_true(plain.get_surface_count() <= full.get_surface_count(), "nie mehr Oberflächen")
	assert_eq(_vertex_count(plain), _vertex_count(full), "Eckpunkte bleiben gleich")
	var has_plain := false
	for s: int in plain.get_surface_count():
		var mat: Material = plain.surface_get_material(s)
		if mat is StandardMaterial3D and mat.vertex_color_use_as_albedo:
			has_plain = true
			var colors: PackedColorArray = plain.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
			assert_true(colors.size() > 0, "Vertex-Farben gefüllt")
	assert_true(has_plain, "gemergte Klartext-Oberfläche vorhanden")
	inst.free()


## Vertex count of all surfaces of a mesh.
func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for s: int in mesh.get_surface_count():
		total += mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
	return total


## flatten_suffix only takes parts with the suffix (here the `_fern` mesh):
## fewer vertices than the full mesh, more than zero.
func test_flatten_suffix_takes_only_fern() -> void:
	var inst: Node3D = load(POLLER).instantiate()
	var full := GlbFlattener.flatten(inst, PackedStringArray())
	var fern := GlbFlattener.flatten_suffix(inst, "_fern")
	assert_true(_vertex_count(fern) > 0, "Fern-Mesh hat Eckpunkte")
	assert_true(_vertex_count(fern) < _vertex_count(full), "Fern-Mesh ist grober als nah")
	inst.free()
