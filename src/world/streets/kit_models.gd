class_name KitModels
extends Node3D
## Scene instances of the modelled kit parts of a [StreetKindIndex]: bridge piers
## ([BridgePierModel]), abutments ([BridgeAbutmentModel]) and edges ([BridgeRailModel]) of
## every bridge stretch, the lining of every tunnel tube ([TunnelLiningModel]).
## Snow (like [TunnelPortals]) adds the `_winter` twins at the same place. Only
## the near models are shown (the `_fern` parts stay hidden).

var winter := false
var _parts: Array = []
var _wait := 0.0


func _ready() -> void:
	name = "Bausatzmodelle"


## Places the piers of [param idx] (may be null); others go.
func sync(idx: StreetKindIndex) -> void:
	_parts = []
	if idx != null and idx.field != null:
		var ground := func(x: float, z: float) -> float: return idx.field.height_at(x, z)
		for p: Array in idx.piers:
			var q: Vector3 = p[0]
			if BridgePierModel.covers(q.y - idx.field.height_at(q.x, q.z)):
				var w := StreetGraph.band_half(maxi(int(p[3]) if p.size() > 3 else 0, 0)) * 2.0
				_parts.append_array(BridgePierModel.parts(q, p[1], w, ground))
		_abutments(idx)
		_tunnels(idx)
	_show()


## Abutments at both ends of every bridge stretch ([BridgeAbutmentModel]) and the edges
## (railing, cap, lamps: [BridgeRailModel]).
func _abutments(idx: StreetKindIndex) -> void:
	for r: StreetPlanData.Poly in idx.polys:
		var w := StreetGraph.band_half(maxi(r.cls, 0)) * 2.0
		var walk := (
			StreetGraph.SIDEWALK_WIDTH[clampi(r.cls, 0, StreetGraph.SIDEWALK_WIDTH.size() - 1)]
			> 0.0
		)
		for run: Array in StreetKind.runs(r.kinds, StreetKind.BRIDGE):
			if BridgeRailModel.available():
				var edge := BridgeRailModel.parts(r.points, run[0], run[1], w * 0.5, walk)
				_parts.append_array(edge)
			for k: int in 2:
				var hit := StreetKindCut.at(r.points, float(run[k]))
				var q: Vector3 = hit[0]
				var into: Vector2 = hit[1] if k == 0 else -(hit[1] as Vector2)
				var g := idx.field.height_at(q.x, q.z)
				if BridgeAbutmentModel.covers(q.y - g) and not idx.field.is_water_at(q.x, q.z):
					_parts.append_array(BridgeAbutmentModel.parts(q, into, w, g))


## Lining of every tunnel tube behind its portals ([TunnelLiningModel]).
func _tunnels(idx: StreetKindIndex) -> void:
	if not TunnelLiningModel.available():
		return
	for r: StreetPlanData.Poly in idx.polys:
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


func _show() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for part: Array in _parts:
		_add(str(part[0]), part[1])
		var w := str(part[0]).replace(".glb", "_winter.glb")
		if winter and ResourceLoader.exists(w):
			_add(w, part[1])


func _add(path: String, at: Transform3D) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	inst.transform = at
	for n: Node in inst.find_children("*_fern", "Node3D", true, false):
		(n as Node3D).visible = false
	add_child(inst)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _parts.is_empty():
		return
	_wait = TunnelPortals.INTERVAL
	var w: Variant = RenderingServer.global_shader_parameter_get(&"weather")
	var snowy := (w as Vector4).y >= TunnelPortals.SNOW_FROM if w is Vector4 else false
	if snowy != winter:
		winter = snowy
		_show()
