class_name KitModels
extends Node3D
## Scene instances of the modelled kit parts of a [StreetKindIndex]: bridge piers
## ([BridgePierModel]), abutments ([BridgeAbutmentModel]) and edges ([BridgeRailModel]) of
## every bridge stretch, the lining of every tunnel tube ([TunnelLiningModel]).
## Snow comes from [SnowCaps] (procedural caps on every model), like on the
## buildings. Only the near models are shown (the `_fern` parts stay hidden).
## After a change of the streets only the parts that differ are exchanged, a few per frame.

## Time per frame for exchanging parts (ms).
const BUDGET_MS := 6.0

var _parts: Array = []
var _idx: StreetKindIndex
## [file, Transform3D] of every part shown -> its nodes.
var _shown := {}
var _steps := StepQueue.new()


func _ready() -> void:
	name = "Bausatzmodelle"


func _process(_delta: float) -> void:
	if not _steps.is_empty():
		_steps.run(BUDGET_MS)


## Places the parts of [param idx] (may be null); others go. The first ones stand at once,
## later changes follow over the next frames.
func sync(idx: StreetKindIndex) -> void:
	if idx == _idx and idx != null:
		return
	_idx = idx
	var first := _shown.is_empty() and _steps.is_empty()
	_steps.drop()
	_steps.add(_collect)
	if first or not is_inside_tree() or WorldLoadScreen.is_active():
		_steps.finish()


## Whether parts still have to be exchanged.
func is_busy() -> bool:
	return not _steps.is_empty()


## Exchanges all that is left right now.
func settle() -> void:
	_steps.finish()


func _collect() -> void:
	_parts = []
	var idx := _idx
	if idx == null or idx.field == null:
		_steps.add(_exchange)
		return
	var ground := func(x: float, z: float) -> float: return idx.field.height_at(x, z)
	for p: Array in idx.piers:
		var q: Vector3 = p[0]
		if BridgePierModel.covers(q.y - idx.field.height_at(q.x, q.z)):
			var w := StreetGraph.band_half(maxi(int(p[3]) if p.size() > 3 else 0, 0)) * 2.0
			_parts.append_array(BridgePierModel.parts(q, p[1], w, ground))
	for r: StreetPlanData.Poly in idx.polys:
		_steps.add(_abutments.bind(idx, r))
		_steps.add(_tunnels.bind(idx, r))
	_steps.add(_exchange)


## Abutments at both ends of every bridge stretch of [param r] ([BridgeAbutmentModel]) and the
## edges (railing, cap, lamps: [BridgeRailModel]).
func _abutments(idx: StreetKindIndex, r: StreetPlanData.Poly) -> void:
	var w := StreetGraph.band_half(maxi(r.cls, 0)) * 2.0
	var cls := clampi(r.cls, 0, StreetGraph.SIDEWALK_WIDTH.size() - 1)
	var walk := StreetGraph.SIDEWALK_WIDTH[cls] > 0.0
	for run: Array in StreetKind.runs(r.kinds, StreetKind.BRIDGE):
		if BridgeRailModel.available():
			_parts.append_array(BridgeRailModel.parts(r.points, run[0], run[1], w * 0.5, walk))
		for k: int in 2:
			var hit := StreetKindCut.at(r.points, float(run[k]))
			var q: Vector3 = hit[0]
			var into: Vector2 = hit[1] if k == 0 else -(hit[1] as Vector2)
			var g := idx.field.height_at(q.x, q.z)
			if BridgeAbutmentModel.covers(q.y - g) and not idx.field.is_water_at(q.x, q.z):
				_parts.append_array(BridgeAbutmentModel.parts(q, into, w, g))


## Lining of the tunnel tubes of [param r] behind their portals ([TunnelLiningModel]).
func _tunnels(idx: StreetKindIndex, r: StreetPlanData.Poly) -> void:
	if not TunnelLiningModel.available():
		return
	var half := TunnelMesher.half_of(r.cls)
	var road := StreetGraph.road_half(maxi(r.cls, 0))
	for run: Array in StreetKind.runs(r.kinds, StreetKind.TUNNEL):
		var a := float(run[0]) + TunnelMesher.inset(idx.portals, r, float(run[0]))
		var b := float(run[1]) - TunnelMesher.inset(idx.portals, r, float(run[1]))
		var pts := StreetKindCut.between(r.points, a, b)
		if pts.size() >= 2:
			_parts.append_array(TunnelLiningModel.parts(pts, half, road))


## Number of placed model parts (tests).
func part_count() -> int:
	return get_child_count()


## File and place of every part shown, sorted (tests).
func parts_shown() -> PackedStringArray:
	var out := PackedStringArray()
	for key: Array in _shown:
		for n: Node3D in _shown[key]:
			out.append("%s %s" % [key[0], n.transform])
	out.sort()
	return out


## Finds the parts that went and the new ones; they change places in small steps.
func _exchange() -> void:
	var old := _shown
	_shown = {}
	var fresh: Array = []
	for part: Array in _parts:
		var key := [str(part[0]), part[1]]
		var there: Array = old.get(key, [])
		if there.is_empty():
			fresh.append(key)
		else:
			_shown.get_or_add(key, []).append(there.pop_back())
	var gone: Array = []
	for there: Array in old.values():
		gone.append_array(there)
	_steps.add_while(_put_next.bind(fresh))
	_steps.add_while(_take_away.bind(gone))
	# Parts not standing yet must be known, or a change in between would forget the others.
	for n: Node3D in gone:
		_shown.get_or_add([&"", n], []).append(n)


func _take_away(gone: Array) -> bool:
	if gone.is_empty():
		return false
	var n: Node3D = gone.pop_back()
	_shown.erase([&"", n])
	remove_child(n)
	n.queue_free()
	return not gone.is_empty()


func _put_next(fresh: Array) -> bool:
	if fresh.is_empty():
		return false
	var key: Array = fresh.pop_back()
	var node := _add(key[0], key[1])
	if node != null:
		_shown.get_or_add(key, []).append(node)
	return not fresh.is_empty()


func _add(path: String, at: Transform3D) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	inst.transform = at
	for n: Node in inst.find_children("*_fern", "Node3D", true, false):
		(n as Node3D).visible = false
	add_child(inst)
	SnowCapCover.cover_scene(inst)
	return inst
