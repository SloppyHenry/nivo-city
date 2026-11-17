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


## Eckpunktzahl aller Oberflächen einer Mesh.
func _vertex_count(mesh: ArrayMesh) -> int:
	var total := 0
	for s: int in mesh.get_surface_count():
		total += mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size()
	return total
