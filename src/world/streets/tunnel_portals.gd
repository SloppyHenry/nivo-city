class_name TunnelPortals
extends Node3D
## Scene instances of the modelled tunnel portals ([TunnelPortalModel]) at the mouths of
## [method sync]. Snow comes from [SnowCaps] (procedural caps). Only the near model is
## shown (the `_fern` part of the GLB stays hidden; `_aussen` is the near body).

const HIDE: Array[String] = ["_fern"]

var _mouths: Array = []
## Model, place and direction of every mouth shown.
var _shown: Array = []


func _ready() -> void:
	name = "TunnelPortale"


## Places the models of [param mouths] ([method TunnelPortal.of_line]); others go.
func sync(mouths: Array) -> void:
	_mouths = mouths.filter(func(m: Dictionary) -> bool: return not str(m["model"]).is_empty())
	var now := _mouths.map(func(m: Dictionary) -> Array: return [m["model"], m["pos"], m["dir"]])
	if now == _shown:
		return
	_shown = now
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for m: Dictionary in _mouths:
		var scene := load(str(m["model"])) as PackedScene
		if scene != null:
			var inst := place(scene.instantiate() as Node3D, m)
			add_child(inst)
			SnowCapCover.cover_scene(inst)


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
