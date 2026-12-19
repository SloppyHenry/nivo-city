class_name TunnelMesher
extends RefCounted
## Tunnel tubes along the stretches of kind TUNNEL ([StreetKind]): side walls, ceiling and
## an amber light band below the ceiling, built procedurally every [constant STEP] m. The
## road surface inside comes from [StreetMesher] as everywhere. Mouths: [TunnelPortal].

## Clear height above the roadway and room beside the band in m.
const HEIGHT := 5.5
const SIDE := 0.6
## Wall thickness (the tube is visible from above in the underground view) in m.
const WALL := 0.4
## Step along the line in m; width of the light band in m.
const STEP := 2.0
const LIGHT_W := 0.3


## Surfaces of all tunnels of the plan behind [param kinds]: {"tube", "light", "portal",
## "portal_light"} (each a [StreetMesher.Surface]); empty surfaces without tunnels.
static func build(kinds: StreetKindIndex, _ground: GroundHeight) -> Dictionary:
	var out := {
		"tube": StreetMesher.Surface.new(),
		"light": StreetMesher.Surface.new(),
		"portal": StreetMesher.Surface.new(),
		"portal_light": StreetMesher.Surface.new(),
	}
	if kinds == null:
		return out
	var mouths := kinds.portals if not kinds.portals.is_empty() else []
	for r: StreetPlanData.Poly in kinds.polys:
		var half := half_of(r.cls)
		for run: Array in StreetKind.runs(r.kinds, StreetKind.TUNNEL):
			var a := float(run[0]) + inset(mouths, r, float(run[0]))
			var b := float(run[1]) - inset(mouths, r, float(run[1]))
			var pts := StreetKindCut.between(r.points, a, b)
			if pts.size() >= 2:
				_tube(out["tube"], out["light"], pts, half)
	for p: Dictionary in mouths:
		TunnelPortalMesh.add(out["portal"], out["portal_light"], p)
	return out


## Half clear width of the tube for class [param cls]: roadway plus the emergency walk
## (sidewalks don't go through a tunnel), as the portal models expect.
static func half_of(cls: int) -> float:
	return StreetGraph.road_half(maxi(cls, 0)) + SIDE


## Portal depth at station [param s] of line [param r] (the tube starts behind the portal).
static func inset(mouths: Array, r: StreetPlanData.Poly, s: float) -> float:
	for m: Dictionary in mouths:
		if m["poly"] == r and absf(float(m["s"]) - s) < 0.01:
			return float(m["depth"])
	return 0.0


static func _tube(
	tube: StreetMesher.Surface, light: StreetMesher.Surface, pts: Array[Vector3], half: float
) -> void:
	var length := StreetKindCut.length(pts)
	var n := maxi(1, ceili(length / STEP))
	var prev: Array = []
	for i: int in n + 1:
		var at := StreetKindCut.at(pts, length * float(i) / n)
		if not prev.is_empty():
			_ring(tube, prev, at, half)
			if not TunnelLiningModel.available():
				_band(light, prev, at)
		prev = at


## Walls and ceiling between two cross-sections (inner and outer faces).
static func _ring(tube: StreetMesher.Surface, a: Array, b: Array, half: float) -> void:
	var down := Vector3.DOWN * 0.4
	var up := Vector3.UP * HEIGHT
	for side: float in [-1.0, 1.0]:
		for off: float in [0.0, WALL]:
			var pa := BridgeMesher.edge_point(a, (half + off) * side)
			var pb := BridgeMesher.edge_point(b, (half + off) * side)
			tube.add_quad(pa + down, pb + down, pb + up, pa + up)
	for lift: float in [HEIGHT, HEIGHT + WALL]:
		var y := Vector3.UP * lift
		var w := half + WALL
		tube.add_quad(
			BridgeMesher.edge_point(a, -w) + y,
			BridgeMesher.edge_point(b, -w) + y,
			BridgeMesher.edge_point(b, w) + y,
			BridgeMesher.edge_point(a, w) + y
		)


## Light band in the middle of the ceiling.
static func _band(light: StreetMesher.Surface, a: Array, b: Array) -> void:
	var y := Vector3.UP * (HEIGHT - 0.05)
	var w := LIGHT_W * 0.5
	light.add_quad(
		BridgeMesher.edge_point(a, -w) + y,
		BridgeMesher.edge_point(b, -w) + y,
		BridgeMesher.edge_point(b, w) + y,
		BridgeMesher.edge_point(a, w) + y
	)
