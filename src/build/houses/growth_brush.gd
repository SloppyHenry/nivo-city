class_name GrowthBrush
extends RefCounted
## Growth brush of [GreenTool]: forest, meadow, bushes, rock and reed scattered by rules of
## height, slope, distance to water and blocked ground (streets, houses), computed in Rust
## (`GreeneryScatterNative`). Spots are fixed in the world, so painting twice over the same ground
## adds nothing. The plants become ordinary greenery objects ([member MapData.greenery_objects])
## and are drawn like all greenery (MultiMesh per cell). Rock and reed come in four sizes each;
## rocks sink into the ground ([constant GreeneryGenerator.ROCK_SINK]).

const KIND_NAMES: Array[String] = ["Wald", "Wiese", "Büsche", "Fels", "Schilf"]
## Species per kind (first existing ones are used).
const SPECIES: Array = [
	[
		"baeume/stufenbaum_breit_gruen",
		"baeume/stufenbaum_breit_luft_gruen",
		"baeume/stufenbaum_mittel_gruen",
		"baeume/plattenbaum_gruen",
		"baeume/dachbaum_gruen",
		"baeume/blockkrone_gruen",
		"baeume/blockbirke_gruen",
	],
	[
		"gras/gras_bueschel_gruen",
		"gras/gras_cluster_gruen",
		"gras/klee_s0",
		"pflanzen/wildblumen",
		"pflanzen/wildgras_hoch",
	],
	[
		"pflanzen/busch_rund",
		"pflanzen/busch_beeren",
		"pflanzen/busch_moos",
		"pflanzen/strauch_wild",
	],
	["gras/fels_klein_s0", "gras/fels_mittel_s0", "gras/fels_gross_s0", "gras/fels_riese_s0"],
	[
		"gras/schilf_klein_s0",
		"gras/schilf_mittel_s0",
		"gras/schilf_gross_s0",
		"gras/schilf_hoch_s0",
		"pflanzen/schilf_rohrkolben",
		"pflanzen/ufer_schilf",
	],
]
## Kind weights per preset of the green bar (forest, meadow, bushes, rock, reed).
const MIXES := {
	"park": [0.5, 1.0, 0.6, 0.1, 0.3],
	"wald": [1.0, 0.15, 0.3, 0.4, 0.3],
	"wiese": [0.05, 1.0, 0.2, 0.2, 0.5],
}
## Distance kept to the street bands in m.
const MARGIN := 1.5
const SEED := 4711


static func available() -> bool:
	return ClassDB.class_exists(&"GreeneryScatterNative")


## Fills the circle at [param c] with radius [param r] (or, if r ≤ 0, the rectangle [param rect])
## for [param tool]; returns the number of new plants. [param live] shows them at once (brush
## stroke); otherwise the undo step of [method HouseActions.commit] brings them into the scene.
static func fill(
	tool: GreenTool, c: Vector2, r: float, rect: Rect2 = Rect2(), live: bool = true
) -> int:
	var f := tool.field
	if f == null or not available():
		return 0
	var center := c if r > 0.0 else rect.get_center()
	var reach := r if r > 0.0 else rect.size.length() * 0.5
	var spots := scatter(f, tool, center, reach, Vector3(c.x, c.y, r), rect)
	var have := {}
	for p: GlbPlacement in tool.cells.kit_near(center, reach + 2.0):
		if p.area_name == "GREENERY":
			have[_key(Vector2(p.transform.origin.x, p.transform.origin.z))] = true
	var added := 0
	for i: int in range(0, spots.size(), 3):
		var p := Vector2(spots[i], spots[i + 1])
		if have.has(_key(p)):
			continue
		var o := plant(p, int(spots[i + 2]))
		if o.is_empty():
			continue
		tool.actions.map.greenery_objects.append(o)
		if live:
			tool.actions.sync.add_green(o)
		have[_key(p)] = true
		added += 1
	return added


## Raw spots (x, z, kind …) of the native scatter around [param center].
static func scatter(
	f: HeightField, tool: GreenTool, center: Vector2, reach: float, circle: Vector3, rect: Rect2
) -> PackedFloat32Array:
	var lines: Array[PackedVector3Array] = []
	for b: BuildingSnap.Band in tool.actions.bands_near(center, reach + 20.0, true):
		var h := b.half + MARGIN
		lines.append(PackedVector3Array([Vector3(b.a.x, b.a.y, h), Vector3(b.b.x, b.b.y, h)]))
	var polys: Array[PackedVector2Array] = tool.cells.footprints_near(center, reach + 20.0)
	var mix: Array = MIXES.get(tool.preset, [1.0, 1.0, 1.0, 1.0, 1.0])
	return ClassDB.class_call_static(
		&"GreeneryScatterNative",
		&"scatter",
		f.heights,
		Vector2i(f.cols, f.rows),
		f.origin,
		f.cell,
		water_cells(f),
		f.waters.rivers,
		polys,
		lines,
		circle,
		rect,
		tool.density,
		PackedFloat32Array(mix),
		SEED
	)


## Water cells of [param f]: sea/canal cells, lakes and dam lakes.
static func water_cells(f: HeightField) -> PackedByteArray:
	var w := f.water.duplicate()
	for l: Dictionary in f.waters.lakes:
		for ci: int in l["zellen"] as PackedInt32Array:
			w[ci] = 1
	for d: Dictionary in f.waters.works.list:
		for ci: int in d.get("zellen", PackedInt32Array()) as PackedInt32Array:
			w[ci] = 1
	return w


## Greenery object of [param kind] at [param p] (species, turn and size from the spot); empty
## if no model of the kind exists.
static func plant(p: Vector2, kind: int) -> Dictionary:
	var list: Array = SPECIES[clampi(kind, 0, SPECIES.size() - 1)]
	var h := hash(_key(p))
	var key := str(list[h % list.size()])
	if not BuildingAssets.exists(key):
		key = str(list[0])
		if not BuildingAssets.exists(key):
			return {}
	return {
		"key": key,
		"x": snappedf(p.x, 0.01),
		"z": snappedf(p.y, 0.01),
		"rot": snappedf(float(h % 3600) * 0.1, 0.1),
		"scale": snappedf(0.8 + float((h >> 12) % 400) / 1000.0, 0.001),
	}


static func _key(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))
