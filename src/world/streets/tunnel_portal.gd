class_name TunnelPortal
extends RefCounted
## Tunnel mouth: where a cut turns into a tunnel ([StreetKind]). Procedural portal: a
## facade with the opening (pillars, lintel up to the hill), a neon outline and retaining
## walls along the cut. Every portal is described by a dictionary {"pos" (roadway at the
## mouth), "dir" (xz, into the tunnel), "half" (half inner width), "top" (hill height),
## "width" (road width)} so a modelled portal can replace the procedural one later
## ([method model_path]); the terrain opens there ([TerrainView.set_portals]).

## Facade beyond the opening at each side and above the hill, thickness, in m.
const FRAME := 2.5
const ABOVE := 0.8
const DEPTH := 1.2
## Retaining walls: length along the cut and thickness in m.
const WING := 18.0
const WING_T := 0.6
## Width of the neon outline in m.
const GLOW := 0.25
## Planned models per road width (8, 16, 24 m); not there yet.
const MODEL := "res://resources/models/tunnel/portal_%d.glb"


## Model for road width [param width] if it exists, otherwise "" (procedural portal).
static func model_path(width: float) -> String:
	var p := MODEL % roundi(width)
	return p if ResourceLoader.exists(p) else ""


## Portals of all streets of [param plan].
static func of_plan(plan: StreetPlanData, ground: GroundHeight) -> Array:
	var out: Array = []
	for r: StreetPlanData.Poly in plan.roads:
		if not StreetKind.runs(r.kinds, StreetKind.TUNNEL).is_empty():
			out.append_array(of_line(r, ground))
	return out


## Portals of line [param r] (at every border between a tunnel and an open stretch).
static func of_line(r: StreetPlanData.Poly, ground: GroundHeight) -> Array:
	var out: Array = []
	var total := StreetKindCut.length(r.points)
	for run: Array in StreetKind.runs(r.kinds, StreetKind.TUNNEL):
		for k: int in 2:
			var s := float(run[k])
			if s < 0.01 or s > total - 0.01:
				continue
			var at := StreetKindCut.at(r.points, s)
			var dir: Vector2 = at[1] if k == 0 else -(at[1] as Vector2)
			var p: Vector3 = at[0]
			var inside := Vector2(p.x, p.z) + dir * (DEPTH + 2.0)
			var hill := ground.height_at(inside.x, inside.y) if ground != null else p.y
			var w := StreetGraph.ROAD_WIDTH[maxi(r.cls, 0)]
			(
				out
				. append(
					{
						"pos": p,
						"dir": dir,
						"half": TunnelMesher.half_of(r.cls),
						"top": maxf(hill, p.y + TunnelMesher.HEIGHT + 1.0) + ABOVE,
						"width": w,
						"line": r.points,
						"s": s,
						"out": -1.0 if k == 0 else 1.0,
					}
				)
			)
	return out


## Facade, outline and retaining walls of portal [param p].
static func add(surf: StreetMesher.Surface, glow: StreetMesher.Surface, p: Dictionary) -> void:
	if not model_path(float(p["width"])).is_empty():
		_wings(surf, p)
		return
	var at := [p["pos"], p["dir"]]
	var half: float = p["half"]
	var base: Vector3 = (p["pos"] as Vector3) + Vector3.DOWN * 0.5
	var h := TunnelMesher.HEIGHT
	var top: float = float(p["top"]) - base.y
	for side: float in [-1.0, 1.0]:
		_slab(surf, at, side * (half + FRAME * 0.5), FRAME * 0.5, 0.0, top)
	_slab(surf, at, 0.0, half, h + 0.5, top)
	for side: float in [-1.0, 1.0]:
		_slab(glow, at, side * (half - GLOW * 0.5), GLOW * 0.5, 0.0, h + 0.5, -0.05)
	_slab(glow, at, 0.0, half, h + 0.5 - GLOW, h + 0.5, -0.05)
	_wings(surf, p)


## Box at lateral offset [param lat] (half width [param hw]) from [param y0] to [param y1]
## above the mouth, [constant DEPTH] deep, shifted by [param push] along the axis.
static func _slab(
	s: StreetMesher.Surface, at: Array, lat: float, hw: float, y0: float, y1: float, push := 0.0
) -> void:
	var p: Vector3 = at[0]
	var d: Vector2 = at[1]
	var ax := Vector3(-d.y, 0.0, d.x) * hw
	var az := Vector3(d.x, 0.0, d.y) * (DEPTH * 0.5)
	var c := BridgeMesher.edge_point(at, lat) + Vector3(d.x, 0.0, d.y) * (DEPTH * 0.5 + push)
	c.y = p.y - 0.5 + (y0 + y1) * 0.5
	BridgeMesher.box(s, c, ax, Vector3.UP * ((y1 - y0) * 0.5), az)


## Retaining walls on both sides of the cut in front of the mouth, up to the terrain.
static func _wings(s: StreetMesher.Surface, p: Dictionary) -> void:
	var line: Array[Vector3] = p["line"]
	var half: float = p["half"]
	var step := 2.0
	var k := 0.0
	while k < WING:
		var s0 := float(p["s"]) + float(p["out"]) * k
		var s1 := float(p["s"]) + float(p["out"]) * minf(k + step, WING)
		var a := StreetKindCut.at(line, s0)
		var b := StreetKindCut.at(line, s1)
		var hi := lerpf(float(p["top"]), (a[0] as Vector3).y + 1.0, k / WING)
		for side: float in [-1.0, 1.0]:
			var m := (
				(
					BridgeMesher.edge_point(a, side * (half + WING_T * 0.5))
					+ BridgeMesher.edge_point(b, side * (half + WING_T * 0.5))
				)
				* 0.5
			)
			var y0 := minf((a[0] as Vector3).y, (b[0] as Vector3).y) - 0.5
			m.y = (y0 + hi) * 0.5
			var d: Vector2 = a[1]
			var along := ((b[0] as Vector3) - (a[0] as Vector3)) * 0.5
			along.y = 0.0
			BridgeMesher.box(
				s, m, Vector3(-d.y, 0.0, d.x) * WING_T * 0.5, Vector3.UP * ((hi - y0) * 0.5), along
			)
		k += step
