class_name TunnelPortal
extends RefCounted
## Tunnel mouths: every border between a tunnel ([StreetKind]) and an open stretch of a
## street. A mouth is a dictionary {"pos" (roadway in the portal plane), "dir" (xz, into the
## tunnel), "half" (half clear width of the tube), "top" (hill height), "width" (road
## width), "hill" (hill above the road), "style" (beton/naturstein), "model" (GLB or ""),
## "depth" (portal depth: the tube starts there), "open_half" (half opening), "poly", "s",
## "out", "room" (length up to the middle of the tunnel)}.
## With a model ([TunnelPortalModel]) the portal is a scene instance
## ([TunnelPortals]), otherwise procedural ([TunnelPortalMesh]); the terrain opens there
## ([TerrainView.set_portals]).

## Styles: map key `portal_stil` of a segment (missing = automatic).
const KEY := "portal_stil"
const AUTO := 0
const CONCRETE := 1
const STONE := 2
const STYLES: Array[String] = ["", "beton", "naturstein"]
## Names for the bar.
const NAMES: Array[String] = ["Auto", "Beton", "Naturstein"]
## From this hill height above the road (m) an automatic portal is of natural stone.
const STONE_FROM := 12.0
## Hill height is read this far inside the tunnel, in m.
const PROBE := 6.0
## Facade top above the hill without a model, in m.
const ABOVE := 0.8


## Style of map segment [param seg] (AUTO without key).
static func style_of(seg: Dictionary) -> int:
	return maxi(STYLES.find(str(seg.get(KEY, ""))), AUTO)


## Writes [param style] into [param seg] (AUTO removes the key).
static func set_style(seg: Dictionary, style: int) -> void:
	seg.erase(KEY)
	if style == CONCRETE or style == STONE:
		seg[KEY] = STYLES[style]


## Mouths of all streets of [param plan].
static func of_plan(plan: StreetPlanData, ground: GroundHeight) -> Array:
	var out: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		if not StreetKind.runs(r.kinds, StreetKind.TUNNEL).is_empty():
			out.append_array(of_line(r, ground))
	return out


## Mouths of line [param r] (not at its ends: there the tunnel goes on in the next line).
static func of_line(r: StreetPlanData.Poly, ground: GroundHeight) -> Array:
	var out: Array = []
	var total := StreetKindCut.length(r.points)
	for run: Array in StreetKind.runs(r.kinds, StreetKind.TUNNEL):
		for k: int in 2:
			var s := float(run[k])
			if s > 0.01 and s < total - 0.01:
				var mouth := _mouth(r, ground, s, k == 0)
				mouth["room"] = (float(run[1]) - float(run[0])) / 2.0
				out.append(mouth)
	return out


static func _mouth(
	r: StreetPlanData.Poly, ground: GroundHeight, s: float, entry: bool
) -> Dictionary:
	var at := StreetKindCut.at(r.points, s)
	var dir: Vector2 = at[1] if entry else -(at[1] as Vector2)
	var p: Vector3 = at[0]
	var inside := Vector2(p.x, p.z) + dir * PROBE
	var hill_y := ground.height_at(inside.x, inside.y) if ground != null else p.y
	var w := StreetGraph.ROAD_WIDTH[maxi(r.cls, 0)]
	var style := r.portal
	if style == AUTO:
		style = STONE if hill_y - p.y >= STONE_FROM else CONCRETE
	var model := TunnelPortalModel.path(w, STYLES[style], false)
	var half := TunnelMesher.half_of(r.cls)
	return {
		"pos": p,
		"dir": dir,
		"half": half,
		"top": maxf(hill_y, p.y + TunnelMesher.HEIGHT + 1.0) + ABOVE,
		"width": w,
		"hill": hill_y - p.y,
		"style": STYLES[style],
		"model": model,
		"depth": TunnelPortalModel.depth(model),
		"open_half": TunnelPortalModel.open_half(model, half),
		"poly": r,
		"line": r.points,
		"s": s,
		"out": -1.0 if entry else 1.0,
	}
