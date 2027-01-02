class_name StreetRim
extends RefCounted
## Where the outer edge of a sidewalk runs down to the ground behind it ([StreetSweep]; the
## shape is made in Rust). Without that the slabs of the sidewalk end 14 cm above those between
## the houses, and their pattern jumps. On bridges, in tunnels and next to squares, whose paving lies as high
## as the sidewalk, the edge stays level.

## Height of a sidewalk above the ground (m): so far the edge goes down.
const FALL := StreetMesher.Y_OFFSET + StreetMesher.SIDEWALK_LIFT
## Meta key on a [StreetGraph] while its surfaces are built.
const KEY := &"street_rim"
## Spacing of the places looked at along a street (m).
const STEP := 4.0
## Further than this from the sidewalk a square no longer matters (m).
const BESIDE := 2.0
## Streets without a known kind count as bridges from this height on (m).
const HIGH := 0.5

## Can be switched off for before/after comparisons (level up to the edge).
static var enabled := true

var _kinds: StreetKindIndex = null
## Center (xz) and largest radius of every square.
var _squares: Array[Vector3] = []


static func of(plan: StreetPlanData) -> StreetRim:
	var out := StreetRim.new()
	out._kinds = plan.kind_index
	for p: StreetPlanData.Plaza in plan.plazas:
		out._squares.append(Vector3(p.center.x, maxf(p.radius, maxf(p.rx, p.ry)), p.center.z))
	return out


## How far the outer edge lies lower at [param p] on the axis of a street of class [param cls];
## 0 while [param graph] is not built for the mesh.
static func fall_at(graph: StreetGraph, p: Vector3, cls: int) -> float:
	var rim := graph.get_meta(KEY) as StreetRim if graph.has_meta(KEY) else null
	return FALL if enabled and rim != null and rim._on_ground(p, cls) else 0.0


## [param frames] ([method StreetSweep.frames]) of a street of class [param cls] with more of
## them where its edge changes between level and lowered.
static func split(graph: StreetGraph, frames: Array, cls: int) -> Array:
	var out: Array = frames.slice(0, 1)
	for k: int in range(1, frames.size()):
		var a: Vector3 = frames[k - 1][0]
		var b: Vector3 = frames[k][0]
		var side := Vector2(b.x - a.x, b.z - a.z).normalized().orthogonal()
		if side.dot(frames[k][1]) < 0.0:
			side = -side
		var n := ceili(a.distance_to(b) / STEP)
		var falls: Array[float] = []
		for i: int in n + 1:
			falls.append(fall_at(graph, a.lerp(b, float(i) / maxi(n, 1)), cls))
		for i: int in range(1, n):
			if falls[i] != falls[i - 1] or falls[i] != falls[i + 1]:
				out.append([a.lerp(b, float(i) / n), side])
		out.append(frames[k])
	return out


func _on_ground(p: Vector3, cls: int) -> bool:
	var at := Vector2(p.x, p.z)
	for s: Vector3 in _squares:
		if at.distance_to(Vector2(s.x, s.z)) < s.y + StreetGraph.band_half(cls) + BESIDE:
			return false
	var kind := -1 if _kinds == null else _kinds.kind_at(p)
	return absf(p.y) < HIGH if kind < 0 else kind == StreetKind.GROUND
