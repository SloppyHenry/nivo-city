class_name StreetKind
extends RefCounted
## Construction kind per stretch of a street: on the ground, on an embankment or in a cut,
## bridge, tunnel (Rust [code]StreetKindNative[/code]). It follows from the profile against
## terrain and water: more than [constant BRIDGE_ABOVE] m above the ground or over water a
## bridge, more than [constant TUNNEL_BELOW] m below it a tunnel. A street built as bridge
## or tunnel (map key `bauart`) is one wherever it leaves the ground and crosses other
## streets without a junction. Stretches are stored per line in
## [member StreetPlanData.Poly.kinds] as three floats each (start, end, kind).

const GROUND := 0
const EMBANK := 1
const BRIDGE := 2
const TUNNEL := 3
## Thresholds of the automatic detection in m (as in Rust `classify.rs`).
const BRIDGE_ABOVE := 3.0
const TUNNEL_BELOW := 6.0
## Smallest height gap of a crossing without junction in m.
const MIN_GAP := 5.0
## Map key of the forced kind and its values.
const KEY := "bauart"
const FORCED := {"bruecke": BRIDGE, "tunnel": TUNNEL}
## Names for labels and the bar.
const NAMES: Array[String] = ["Boden", "Damm/Einschnitt", "Brücke", "Tunnel"]
const NATIVE := &"StreetKindNative"


static func native() -> bool:
	return ClassDB.class_exists(NATIVE)


## Forced kind of map segment [param seg] (0 = automatic).
static func forced_of(seg: Dictionary) -> int:
	return int(FORCED.get(str(seg.get(KEY, "")), 0))


## Writes [param kind] into [param seg] (automatic removes the key).
static func set_forced(seg: Dictionary, kind: int) -> void:
	seg.erase(KEY)
	for k: String in FORCED:
		if FORCED[k] == kind:
			seg[KEY] = k


## Errors of the keys `bauart` and `portal_stil` of map segment [param seg] (validation).
static func key_errors(seg: Dictionary) -> Array[String]:
	var err: Array[String] = []
	if seg.has(KEY) and not FORCED.has(str(seg[KEY])):
		err.append("bauart: bruecke oder tunnel erwartet")
	if seg.has(TunnelPortal.KEY) and TunnelPortal.style_of(seg) == TunnelPortal.AUTO:
		err.append("portal_stil: beton oder naturstein erwartet")
	return err


## Sets [member StreetPlanData.Poly.kinds] of all streets of [param plan] on terrain
## [param f] (null = flat: only forced kinds count).
static func apply(plan: StreetPlanData, f: HeightField) -> void:
	if not native():
		return
	var lines: Array[PackedVector3Array] = []
	var forced := PackedByteArray()
	for r: StreetPlanData.Poly in plan.roads:
		lines.append(PackedVector3Array(r.points))
		forced.append(r.forced)
	var g := TerrainFollowNative.grid(f)
	var out: Array = ClassDB.class_call_static(
		NATIVE, &"kinds", g[0], g[1], g[2], g[3], water(f), lines, forced
	)
	for i: int in plan.roads.size():
		plan.roads[i].kinds = out[i]
	plan.kind_index = null
	var idx := StreetKindIndex.of(plan)
	idx.field = f
	idx.portals = TunnelPortal.of_plan(plan, f)
	idx.place_piers()


## Water of [param f] for Rust: cell flags, lake cells with levels, rivers.
static func water(f: HeightField) -> Dictionary:
	if f == null or (f.waters.is_empty() and f.water.count(0) == f.water.size()):
		return {}
	var cells := PackedInt32Array()
	var levels := PackedFloat32Array()
	for l: Dictionary in f.waters.lakes:
		var zs: PackedInt32Array = l["zellen"]
		cells.append_array(zs)
		var lv := PackedFloat32Array()
		lv.resize(zs.size())
		lv.fill(float(l["pegel"]))
		levels.append_array(lv)
	return {"wasser": f.water, "see_zellen": cells, "see_pegel": levels, "fluesse": f.waters.rivers}


## Kind at station [param s] (GROUND without stretches).
static func at(kinds: PackedFloat32Array, s: float) -> int:
	for i: int in range(0, kinds.size(), 3):
		if s <= kinds[i + 1] + 1e-4:
			return int(kinds[i + 2])
	return GROUND if kinds.is_empty() else int(kinds[kinds.size() - 1])


## Stretches of [param kind]: list of [start, end].
static func runs(kinds: PackedFloat32Array, kind: int) -> Array:
	var out: Array = []
	for i: int in range(0, kinds.size(), 3):
		if int(kinds[i + 2]) == kind:
			out.append([kinds[i], kinds[i + 1]])
	return out


## Total length of [param kind] in m.
static func length_of(kinds: PackedFloat32Array, kind: int) -> float:
	var sum := 0.0
	for r: Array in runs(kinds, kind):
		sum += float(r[1]) - float(r[0])
	return sum


## [param points] cut at the stretch borders: list of {"points", "kind", "a", "b"}
## ("a"/"b" = kind before and after, -1 at the line ends).
static func pieces(points: Array[Vector3], kinds: PackedFloat32Array) -> Array:
	if kinds.size() < 3:
		return [{"points": points, "kind": GROUND, "a": -1, "b": -1}]
	var out: Array = []
	for i: int in range(0, kinds.size(), 3):
		(
			out
			. append(
				{
					"points": StreetKindCut.between(points, kinds[i], kinds[i + 1]),
					"kind": int(kinds[i + 2]),
					"a": int(kinds[i - 1]) if i > 0 else -1,
					"b": int(kinds[i + 5]) if i + 5 < kinds.size() else -1,
				}
			)
		)
	return out.filter(func(p: Dictionary) -> bool: return (p["points"] as Array).size() >= 2)
