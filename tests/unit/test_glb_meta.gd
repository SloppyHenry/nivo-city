extends "res://tests/test_case.gd"
## Tests für GlbMeta (A0.3): extras landen in Godot 4.7 als Meta `extras` an den
## Knoten eine Ebene unter dem Import-Root; JSON-Extras parsen; Blender→Godot.

const AMPEL := "res://assets/models/strasse/ampel.glb"
const LAMPE := "res://assets/models/strasse/strassenlaterne.glb"


## Am Import-Root gelesen: Hauptextras liegen eine Ebene darunter.
func test_extras_on_import_root() -> void:
	var inst: Node = load(AMPEL).instantiate()
	var meta := GlbMeta.extras(inst)
	assert_almost_eq(float(meta.get(&"ausleger_m", 0.0)), 3.0, 0.0001, "ausleger_m = 3")
	assert_almost_eq(float(meta.get(&"hoehe_m", 0.0)), 5.5, 0.0001, "hoehe_m = 5.5")
	inst.free()


## JSON-Extra parst zu Array/Dictionary.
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


## find_part findet Teile am Suffix, sonst null.
func test_find_part() -> void:
	var inst: Node = load(AMPEL).instantiate()
	var rot := GlbMeta.find_part(inst, "licht_rot")
	assert_true(rot != null, "licht_rot gefunden")
	assert_true(rot.name.ends_with("licht_rot"), "Name endet auf Suffix")
	assert_true(GlbMeta.find_part(inst, "gibts_nicht") == null, "fehlender Teil = null")
	inst.free()


## lod liest lod_json als Dictionary mit fern_ab_m (B16); leer ohne Extra.
func test_lod_reads_fern_ab() -> void:
	var inst: Node3D = load("res://assets/models/strasse/poller.glb").instantiate()
	var lod := GlbMeta.lod(inst)
	assert_true(lod.has("fern"), "Fern-Mesh-Name vorhanden")
	assert_true(float(lod.get("fern_ab_m", 0.0)) > 0.0, "fern_ab_m gesetzt")
	inst.free()
	var leer: Node3D = Node3D.new()
	assert_eq(GlbMeta.lod(leer), {}, "Ohne Extra leeres Dictionary")
	leer.free()
