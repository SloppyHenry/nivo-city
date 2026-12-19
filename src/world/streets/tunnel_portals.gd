class_name TunnelPortals
extends Node3D
## Scene instances of the modelled tunnel portals ([TunnelPortalModel]) at the mouths of
## [method sync]. Snow cover (global shader parameter `weather`, y) from
## [constant SNOW_FROM] on swaps to the winter models. Only the near model is shown
## (the `_fern` part of the GLB stays hidden; `_aussen` is the near body).

## Snow cover from which the winter models stand (like the first tree snow stage).
const SNOW_FROM := 0.4
## Seconds between looks at the weather.
const INTERVAL := 2.0
const HIDE: Array[String] = ["_fern"]

var winter := false
var _mouths: Array = []
var _wait := 0.0


func _ready() -> void:
	name = "TunnelPortale"


## Places the models of [param mouths] ([method TunnelPortal.of_line]); others go.
func sync(mouths: Array) -> void:
	_mouths = mouths.filter(func(m: Dictionary) -> bool: return not str(m["model"]).is_empty())
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for m: Dictionary in _mouths:
		var path := str(m["model"])
		var w := TunnelPortalModel.winter_of(path) if winter else ""
		var scene := load(w if not w.is_empty() else path) as PackedScene
		if scene != null:
			add_child(place(scene.instantiate() as Node3D, m))


## [param inst] at mouth [param m]: origin on the roadway, the tunnel (model -Z) along "dir".
static func place(inst: Node3D, m: Dictionary) -> Node3D:
	var d: Vector2 = m["dir"]
	inst.transform = Transform3D(
		Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP), m["pos"] as Vector3
	)
	for n: Node in inst.find_children("*", "Node3D", true, false):
		for suffix: String in HIDE:
			if String(n.name).ends_with(suffix):
				(n as Node3D).visible = false
	return inst


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _mouths.is_empty():
		return
	_wait = INTERVAL
	var w: Variant = RenderingServer.global_shader_parameter_get(&"weather")
	var snowy := (w as Vector4).y >= SNOW_FROM if w is Vector4 else false
	if snowy != winter:
		winter = snowy
		sync(_mouths)
