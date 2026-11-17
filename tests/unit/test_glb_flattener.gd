extends "res://tests/test_case.gd"
## Tests für GlbFlattener (A0.4): Verschmelzen aller Mesh-Teile relativ zum
## Root, eine Oberfläche je Material, Skip-Teile bleiben draußen.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const POLLER := "res://assets/models/strasse/poller.glb"
const LICHT_SKIP: PackedStringArray = [
	"licht_rot", "licht_gelb", "licht_gruen", "licht2_rot", "licht2_gelb", "licht2_gruen", "taster"
]


## Alle Teile ohne Skip: Eckpunktzahl = Summe aller Oberflächen.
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


## Mit Skip bleiben die Licht-Teile der Ampel draußen: weniger Eckpunkte,
## Oberflächenzahl = unterschiedliche Materialien der übrigen Teile.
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


## part_transform liefert den lokalen Transform des Teils relativ zum Root.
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


## Merge-Modus (A1.4): nicht-emissive Materialien landen in einer
## Oberfläche mit Vertex-Farbe, emissive behalten ihre — weniger Draw Calls.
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


## Eckpunktzahl aller Oberflächen einer Mesh.
func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for s: int in mesh.get_surface_count():
		total += mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
	return total


## flatten_suffix nimmt nur Teile mit dem Suffix (hier das `_fern`-Mesh, B16):
## weniger Eckpunkte als das volle Mesh, mehr als null.
func test_flatten_suffix_takes_only_fern() -> void:
	var inst: Node3D = load(POLLER).instantiate()
	var full := GlbFlattener.flatten(inst, PackedStringArray())
	var fern := GlbFlattener.flatten_suffix(inst, "_fern")
	assert_true(_vertex_count(fern) > 0, "Fern-Mesh hat Eckpunkte")
	assert_true(_vertex_count(fern) < _vertex_count(full), "Fern-Mesh ist grober als nah")
	inst.free()
