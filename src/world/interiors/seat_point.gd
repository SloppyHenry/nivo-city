class_name SeatPoint
extends RefCounted
## Seat and lying points of the furniture models: empty nodes `<teil>_sitz` / `<teil>_liege`,
## numbered from 1 on pieces with several places. They lie on top of the cushion or mattress.
## A piece takes one person, so the place nearest to its middle counts; it faces the front (-z)
## unless its node is turned (booths with benches facing each other).

const SEAT := "sitz"
const BED := "liege"
const MAX_PLACES := 8
## The front edge is searched up to this far (m) from the point, in steps of [constant STEP];
## there the cushion drops by more than [constant DROP]. Both shins ([constant KNEES] m beside
## the middle) must clear it.
const EDGE_MAX := 0.6
const STEP := 0.02
const DROP := 0.1
const KNEES := 0.12
## No cushion is as low as this (m): such a point belongs on the surface above it, looked for
## up to [constant REACH_UP] (m).
const LOW := 0.3
const REACH_UP := 0.8
## The cloth of deck chairs sags behind its front bar; the thighs lie on the bar (m).
const SAGGING := "liegestuhl"
const BAR := 0.42

## Points of the older furniture series, whose models have no nodes for them:
## {teil: {kind: [x, y, z]}}.
const OLDER := "res://resources/world/sitzpunkte_alt.json"

static var _edges: Dictionary = {}
static var _older: Dictionary = {}


## Point of [param kind] on [param piece] (catalogue id [param teil]) in the piece's space;
## [constant Vector3.INF] if the model has none.
static func of(piece: Node3D, teil: String, kind: String) -> Vector3:
	var node := _middle(piece, teil, kind)
	if node == null:
		return _listed(teil, kind)
	var at := _local(node, piece)
	if teil.contains(SAGGING):
		at.y = maxf(at.y, BAR)
	return at if at.y > LOW else _on_top(piece, at)


static func _listed(teil: String, kind: String) -> Vector3:
	if _older.is_empty():
		_older = JSON.parse_string(FileAccess.get_file_as_string(OLDER))
	var at: Array = (_older.get(teil, {}) as Dictionary).get(kind, [])
	return Vector3.INF if at.is_empty() else Vector3(at[0], at[1], at[2])


## Turn (rad about y) of that point against the front of the piece: beds that stand along a wall
## have their feet to the side.
static func turn(piece: Node3D, teil: String, kind: String) -> float:
	var node := _middle(piece, teil, kind)
	return _frame(node, piece).basis.get_euler().y if node != null else 0.0


static func _middle(piece: Node3D, teil: String, kind: String) -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for node: Node3D in _places(piece, "%s_%s" % [teil, kind]):
		var at := _local(node, piece)
		var d := Vector2(at.x, at.z).length()
		if d < best_d - 0.001:
			best_d = d
			best = node
	return best


## The surface over a point that lies on the floor of the piece ([constant LOW]).
static func _on_top(piece: Node3D, at: Vector3) -> Vector3:
	var top := at.y
	for solid: Array in _solids(piece):
		var to_mesh := solid[1] as Transform3D
		var hit := (solid[0] as TriangleMesh).intersect_segment(
			to_mesh * (at + Vector3.UP * REACH_UP), to_mesh * at
		)
		if not hit.is_empty():
			top = maxf(top, (to_mesh.affine_inverse() * (hit["position"] as Vector3)).y)
	return Vector3(at.x, top, at.z)


## Distance (m) from the seat [param at] to the edge of the cushion towards [param way]
## (piece space); INF if it goes on for more than [constant EDGE_MAX]. Measured once per model.
static func edge(piece: Node3D, teil: String, at: Vector3, way: Vector3) -> float:
	var key := "%s|%s" % [teil, way]
	if not _edges.has(key):
		_edges[key] = _measure_edge(piece, at, way)
	return float(_edges[key])


## The meshes of [param piece] to cast rays at: [[TriangleMesh, piece to mesh], …].
static func _solids(piece: Node3D) -> Array:
	var out: Array = []
	for n: Node in piece.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var tris := mi.mesh.generate_triangle_mesh() if mi.mesh != null else null
		if tris != null:
			out.append([tris, _frame(mi, piece).affine_inverse()])
	return out


static func _measure_edge(piece: Node3D, at: Vector3, way: Vector3) -> float:
	var solids := _solids(piece)
	var side := way.cross(Vector3.UP) * KNEES
	var reach := 0.0
	while reach < EDGE_MAX:
		reach += STEP
		var spot := at + way * reach
		if not _carries(solids, spot + side) and not _carries(solids, spot - side):
			return reach
	return INF


## Is there cushion at the height of [param spot]?
static func _carries(solids: Array, spot: Vector3) -> bool:
	for solid: Array in solids:
		var to_mesh := solid[1] as Transform3D
		var from := to_mesh * (spot + Vector3.UP * DROP)
		var to := to_mesh * (spot + Vector3.DOWN * DROP)
		if not (solid[0] as TriangleMesh).intersect_segment(from, to).is_empty():
			return true
	return false


## On swivel chairs `<teil>_sitz` is the turning mesh itself and its point is `_sitz_1`.
static func _places(piece: Node3D, stem: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for i: int in range(1, MAX_PLACES + 1):
		var node := piece.find_child("%s_%d" % [stem, i], true, false) as Node3D
		if node == null:
			break
		out.append(node)
	var single := piece.find_child(stem, true, false) as Node3D
	if out.is_empty() and single != null and not single is MeshInstance3D:
		out.append(single)
	return out


static func _local(node: Node3D, piece: Node3D) -> Vector3:
	return _frame(node, piece).origin


## Transform of [param node] in the space of [param piece].
static func _frame(node: Node3D, piece: Node3D) -> Transform3D:
	var frame := Transform3D.IDENTITY
	var up := node
	while up != null and up != piece:
		frame = up.transform * frame
		up = up.get_parent() as Node3D
	return frame
