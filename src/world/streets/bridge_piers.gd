class_name BridgePiers
extends Node3D
## Scene instances of the modelled bridge piers ([BridgePierModel]) at the pier places of a
## [StreetKindIndex]. Snow (like [TunnelPortals]) adds the `_winter` twins at the same place.
## Only the near models are shown (the `_fern` parts stay hidden).

var winter := false
var _parts: Array = []
var _wait := 0.0


func _ready() -> void:
	name = "BrueckenPfeiler"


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
	_show()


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
