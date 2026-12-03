extends SceneTree
## G2.10 Passprüfung: baut Avatar-Kombinationen und prüft sie an der Ruhepose.
##   godot --headless --path . --script tools/dev/abnahme/g2_passpruefung.gd
## Ergebnis: docs/pruefung/G2_10_passpruefung.md
##
## Stichprobe statt aller Kombinationen (Kleidung 7·16·8·5 × Köpfe 15·14·10 ≈ 9,4 Mio.):
## 1. Köpfe vollständig: jede Frisur × Kopfbedeckung × Gehäuse (2100), nur Kopfprüfungen.
## 2. Kleidung paarweise: jedes Wertepaar aus Oberteil, Jacke, Hose, Schuhe, Frisur, Hut, Gehäuse
##    und Größe kommt mindestens einmal vor (gierige All-Pairs-Auswahl), volle Prüfung.
## Fehler zwischen zwei Teilen zeigen sich fast immer schon im Paar, daher reicht diese Abdeckung.

const Sample := preload("res://tools/dev/abnahme/g2_stichprobe.gd")
const OUT := "res://docs/pruefung/G2_10_passpruefung.md"
## Würfelraster für Flächenschwerpunkte (halbe Voxel, 1,25 cm).
const Q := 80.0
## Anteil gemeinsamer Flächen zweier Teile, ab dem es als Durchstoßen gilt.
const OVERLAP_TOL := 0.02
## Abstand in Rasterzellen, ab dem ein Teil als „schwebend“ gilt.
const GAP_CELLS := 3
## Zulässige Abweichung der Kopfteil-Größe vom Blender-Verhältnis.
const SIZE_TOL := 0.25
const FIXED_ROLES: Array[String] = [
	"metall",
	"metall_schatten",
	"sohle",
	"bildschirm",
	"bildschirm_rand",
	"aufkleber",
	"kabel",
	"leuchtstreifen",
	"abzeichen",
	"robe_kragen",
	"knoepfe",
	"armband",
	"handschuhe",
	"kuriertasche",
	"kuriertasche_klappe",
	"kopfhoerer"
]

var _figure: Avatar
var _problems: Array[String] = []
var _counts: Dictionary = {"koepfe": 0, "kombis": 0}


func _initialize() -> void:
	_figure = Avatar.new()
	root.add_child(_figure)
	_check_heads()
	var combos: Array[Dictionary] = Sample.pairwise()
	for c: Dictionary in combos:
		_check_combo(c)
	_check_donors()
	_write(combos.size())
	print(
		(
			"Passprüfung: %d Köpfe, %d Kombinationen, %d Probleme"
			% [_counts["koepfe"], combos.size(), _problems.size()]
		)
	)
	quit()


## Farben ohne Lichtrolle auf den Knochen eines Teils fallen beim Ausschneiden weg (Löcher).
## Monitore benennen Unbekanntes am Kopf um, Zubehör wird über den Vergleich geschnitten.
func _check_donors() -> void:
	for slot: String in ["oberteil", "jacke", "hose", "schuhe"]:
		for id: String in Avatar.catalog.options(slot):
			var spec: Dictionary = Avatar.catalog.spec(slot, id)
			if str(spec.get("file", "")) == "":
				continue
			var d: Dictionary = Avatar.extractor.donor(str(spec["file"]))
			var mesh: Mesh = d["mesh"]
			for s: int in mesh.get_surface_count():
				if PartExtractor.role_of(d, s) != "unbekannt":
					continue
				var n: int = _on_bones(d, mesh.surface_get_arrays(s), spec["bones"])
				if n > 0:
					_problems.append(
						(
							"%s/%s: %d Dreiecke der Farbe %s ohne Lichtrolle fehlen"
							% [slot, id, n, mesh.surface_get_material(s).resource_name]
						)
					)


static func _on_bones(d: Dictionary, arrays: Array, bones: Array) -> int:
	var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var stride: int = vb.size() / maxi((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 1)
	var names: PackedStringArray = d["bones"]
	var n := 0
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t: int in range(0, idx.size(), 3):
		if bones.has(names[vb[idx[t] * stride]]):
			n += 1
	return n


func _check_heads() -> void:
	for m: String in AvatarCatalog.MONITORS:
		for f: String in AvatarCatalog.FRISUREN:
			for h: String in AvatarCatalog.KOPFBEDECKUNGEN:
				var c := {"kopf": m, "frisur": f, "kopfbedeckung": h}
				_figure.apply(Sample.config_of(c))
				_counts["koepfe"] += 1
				_head_checks(_label(c), c)


func _check_combo(c: Dictionary) -> void:
	_figure.apply(Sample.config_of(c))
	var label: String = _label(c)
	_head_checks(label, c)
	var cells := {}
	for key: String in _figure._meshes:
		cells[key] = _cells(_figure._meshes[key] as MeshInstance3D)
		_role_check(label, key, _figure._meshes[key] as MeshInstance3D)
	var keys: Array = cells.keys()
	for i: int in keys.size():
		var a: Dictionary = cells[keys[i]]
		var near := false
		for j: int in keys.size():
			if i == j:
				continue
			var b: Dictionary = cells[keys[j]]
			if j > i:
				_overlap(label, keys[i], keys[j], a, b)
			near = near or _touches(a, b)
		if not near and keys.size() > 1:
			_problems.append("%s: Lücke, %s berührt kein anderes Teil" % [label, keys[i]])


## Kopfteile müssen das Gehäuse berühren, oben abschließen (außer Masken und Haar unterm Hut)
## und im Verhältnis zum Gehäuse so groß sein wie in Blender (Abweichung ≤ SIZE_TOL je Achse).
func _head_checks(label: String, c: Dictionary) -> void:
	if not _figure._meshes.has("kopf"):
		_problems.append("%s: kein Monitor" % label)
		return
	var head: AABB = box(
		(_figure._meshes["kopf"] as MeshInstance3D).mesh, ["kabel", "neon", "metall"]
	)
	var specs: Array[Dictionary] = Avatar.catalog.head_specs(
		str(c["kopf"]), str(c["frisur"]), str(c["kopfbedeckung"])
	)
	for i: int in specs.size():
		var key: String = "kopfteil_%d" % i
		if not _figure._meshes.has(key):
			continue
		var part: AABB = box((_figure._meshes[key] as MeshInstance3D).mesh)
		var file: String = str(specs[i]["file"])
		if not part.intersects(head.grow(0.03)):
			_problems.append("%s: %s schwebt neben dem Kopf" % [label, file])
		var want: Vector3 = _blender_ratio(file)
		var have: Vector3 = Vector3(part.size.x / head.size.x, part.size.y / head.size.y, 0)
		for a: int in 2:
			if want[a] > 0.0 and absf(have[a] / want[a] - 1.0) > SIZE_TOL:
				_problems.append(
					(
						"%s: %s Achse %s %.2f statt %.2f × Gehäuse"
						% [label, file, "xy"[a], have[a], want[a]]
					)
				)
		if (
			not file.ends_with("_maske")
			and not file.ends_with("_unter_hut")
			and part.end.y < head.position.y + head.size.y * 0.5
		):
			_problems.append("%s: %s sitzt unter der Kopfmitte" % [label, file])


## Breite und Höhe des Kopfteils relativ zur Gehäusebox, wie Blender es gebaut hat.
static func _blender_ratio(file: String) -> Vector3:
	var d: Dictionary = Avatar.extractor.donor(file)
	var raw: Variant = JSON.parse_string(str((d["extras"] as Dictionary).get("kopf_box_m", "")))
	if not raw is Array:
		return Vector3.ZERO
	var size: Vector3 = box(d["mesh"]).size
	return Vector3(size.x / float(raw[3]), size.y / float(raw[5]), 0)


func _role_check(label: String, key: String, mi: MeshInstance3D) -> void:
	for s: int in mi.mesh.get_surface_count():
		var role: String = mi.mesh.surface_get_name(s)
		var base: String = AvatarColors.DERIVED.get(role, [role])[0]
		if AvatarColors.LISTS.has(base) or FIXED_ROLES.has(role):
			continue
		_problems.append("%s: %s hat ungefärbte Lichtrolle „%s“" % [label, key, role])


func _overlap(label: String, ka: String, kb: String, a: Dictionary, b: Dictionary) -> void:
	var small: Dictionary = a if a.size() < b.size() else b
	var big: Dictionary = b if small == a else a
	var shared := 0
	for cell: Vector3i in small:
		if big.has(cell):
			shared += 1
	if shared > maxi(4, int(small.size() * OVERLAP_TOL)):
		_problems.append(
			"%s: %s und %s überlappen (%d von %d Flächen)" % [label, ka, kb, shared, small.size()]
		)


static func _touches(a: Dictionary, b: Dictionary) -> bool:
	var coarse := {}
	for cell: Vector3i in b:
		coarse[cell / GAP_CELLS] = true
	for cell: Vector3i in a:
		var c: Vector3i = cell / GAP_CELLS
		for dx: int in [-1, 0, 1]:
			for dy: int in [-1, 0, 1]:
				for dz: int in [-1, 0, 1]:
					if coarse.has(c + Vector3i(dx, dy, dz)):
						return true
	return false


## Flächenschwerpunkte eines Teils im Raster (Ruhepose); Haut zählt nicht als eigenes Teil.
static func _cells(mi: MeshInstance3D) -> Dictionary:
	var out := {}
	for s: int in mi.mesh.get_surface_count():
		if mi.mesh.surface_get_name(s).begins_with("haut"):
			continue
		var arrays: Array = mi.mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, idx.size(), 3):
			var c: Vector3 = (pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) * (Q / 3.0)
			out[Vector3i(roundi(c.x), roundi(c.y), roundi(c.z))] = true
	return out


## Box über die benutzten Dreiecke (Flächen-Arrays enthalten auch ungenutzte Punkte).
static func box(mesh: Mesh, skip: Array = []) -> AABB:
	var out := AABB()
	var first := true
	for s: int in mesh.get_surface_count():
		if (mesh as ArrayMesh).surface_get_name(s) in skip:
			continue
		var arrays: Array = mesh.surface_get_arrays(s)
		var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		for i: int in (idx as PackedInt32Array) if idx != null else range(pos.size()):
			out = AABB(pos[i], Vector3.ZERO) if first else out.expand(pos[i])
			first = false
	return out


static func _label(c: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k: String in c:
		parts.append(str(c[k]))
	return "/".join(parts)


func _write(n: int) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_line("# G2.10 Passprüfung\n")
	(
		f
		. store_line(
			"Erzeugt von `tools/dev/abnahme/g2_passpruefung.gd`. Stichprobe und Begründung siehe Skriptkopf.\n"
		)
	)
	f.store_line("- Köpfe (Gehäuse × Frisur × Kopfbedeckung): %d" % _counts["koepfe"])
	f.store_line("- Kombinationen paarweise (Kleidung, Kopf, Größe): %d" % n)
	f.store_line("- Probleme: %d" % _problems.size())
	f.store_line("- Überlappung wird nach der Schichtregel `PartLayers` gemessen (deckungsgleiche")
	f.store_line("  Flächen verliert die untere Schicht). Sichtprüfung: `G2_10_bildtafel.png`.\n")
	var seen := {}
	for p: String in _problems:
		if not seen.has(p):
			seen[p] = true
			f.store_line("- " + p)
	f.close()
