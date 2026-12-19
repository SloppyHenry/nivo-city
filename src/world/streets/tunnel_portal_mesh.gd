class_name TunnelPortalMesh
extends RefCounted
## Procedural tunnel mouth, used where no model exists ([TunnelPortalModel]): a facade with
## the opening (pillars, lintel up to the hill), a neon outline and retaining walls along
## the cut. Portal dictionaries come from [method TunnelPortal.of_line].

## Facade beyond the opening at each side, thickness, in m.
const FRAME := 2.5
const DEPTH := 1.2
## Retaining walls: length along the cut and thickness in m.
const WING := 18.0
const WING_T := 0.6
## Width of the neon outline in m.
const GLOW := 0.25


## Facade, outline and retaining walls of portal [param p].
static func add(surf: StreetMesher.Surface, glow: StreetMesher.Surface, p: Dictionary) -> void:
	if not str(p.get("model", "")).is_empty():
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
