extends "res://tests/test_case.gd"
## Tests rund um glb (zusammengelegt aus 2 Dateien).

# --- glb_flattener -------------------------------------------------
# Tests for GlbFlattener: merging all mesh parts relative to the
# root, one surface per material, skip parts stay out.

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
## surface with vertex color (snow-aware plain material), emissive ones keep theirs.
func test_flatten_merge_plain() -> void:
	var inst: Node3D = load(AMPEL).instantiate()
	var plain := GlbFlattener.flatten(inst, PackedStringArray(), true)
	var full := GlbFlattener.flatten(inst, PackedStringArray())
	assert_true(plain.get_surface_count() <= full.get_surface_count(), "nie mehr Oberflächen")
	assert_eq(_vertex_count(plain), _vertex_count(full), "Eckpunkte bleiben gleich")
	var has_plain := false
	for s: int in plain.get_surface_count():
		var mat: Material = plain.surface_get_material(s)
		if mat == GlbFlattener.plain_material():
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


# --- glb_meta ------------------------------------------------------
# Tests for GlbMeta: in Godot 4.7 extras end up as meta `extras` on the
# nodes one level below the import root; parse JSON extras; Blender→Godot.

const LAMPE := "res://assets/models/strasse/strassenlaterne.glb"


## Read at the import root: the main extras lie one level below.
func test_extras_on_import_root() -> void:
	var inst: Node = load(AMPEL).instantiate()
	var meta := GlbMeta.extras(inst)
	assert_almost_eq(float(meta.get(&"ausleger_m", 0.0)), 3.0, 0.0001, "ausleger_m = 3")
	assert_almost_eq(float(meta.get(&"hoehe_m", 0.0)), 5.5, 0.0001, "hoehe_m = 5.5")
	inst.free()


## A JSON extra parses to an array/dictionary.
func test_json_extra() -> void:
	var inst: Node = load(AMPEL).instantiate()
	var phasen: Variant = GlbMeta.json_extra(inst, &"phasen_json")
	assert_true(phasen is Array, "phasen_json ist Array")
	assert_eq((phasen as Array).size(), 4, "vier Phasen")
	assert_eq(((phasen as Array)[0] as Array)[0], "rot", "erste Phase rot")
	inst.free()


## Direkter Aufruf am Teilknoten liest dessen eigene extras.
func test_extras_on_part() -> void:
	var inst: Node = load(LAMPE).instantiate()
	var lampe := GlbMeta.find_part(inst, "lampe")
	assert_true(lampe != null, "Lampenteil gefunden")
	var meta := GlbMeta.extras(lampe)
	assert_eq(str(meta.get(&"teil", "")), "lampe", "teil = lampe")
	assert_eq(bool(meta.get(&"nacht_an", false)), true, "nacht_an")
	inst.free()


## Blender→Godot: Vector3(x, z, -y).
func test_to_godot() -> void:
	assert_eq(GlbMeta.to_godot([1.0, 2.0, 3.0]), Vector3(1.0, 3.0, -2.0), "Achsen tauschen")


## find_part finds parts by suffix, otherwise null.
func test_find_part() -> void:
	var inst: Node = load(AMPEL).instantiate()
	var rot := GlbMeta.find_part(inst, "licht_rot")
	assert_true(rot != null, "licht_rot gefunden")
	assert_true(rot.name.ends_with("licht_rot"), "Name endet auf Suffix")
	assert_true(GlbMeta.find_part(inst, "gibts_nicht") == null, "fehlender Teil = null")
	inst.free()


## lod reads lod_json as a dictionary with fern_ab_m; empty without an extra.
func test_lod_reads_fern_ab() -> void:
	var inst: Node3D = load("res://assets/models/strasse/poller.glb").instantiate()
	var lod := GlbMeta.lod(inst)
	assert_true(lod.has("fern"), "Fern-Mesh-Name vorhanden")
	assert_true(float(lod.get("fern_ab_m", 0.0)) > 0.0, "fern_ab_m gesetzt")
	inst.free()
	var leer: Node3D = Node3D.new()
	assert_eq(GlbMeta.lod(leer), {}, "Ohne Extra leeres Dictionary")
	leer.free()
