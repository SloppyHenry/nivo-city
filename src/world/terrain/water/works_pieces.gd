class_name WorksPieces
extends Node3D
## Scene instances of the modelled water structure parts ([WorksModels]). Snow (like
## [KitModels]) adds the `_winter` twins at the same place. Only the near models are shown;
## the kink flap (`*_knicklasche`) is hidden at the free ends of a line.

## Snow cover from which the winter twins stand (like the first tree snow stage).
const SNOW_FROM := 0.4
## Seconds between looks at the weather.
const INTERVAL := 2.0

var winter := false
var _parts: Array = []
var _wait := 0.0


func _ready() -> void:
	name = "Wasserbaumodelle"


## Shows [param parts] ([file, Transform3D, free end] each).
func show_parts(parts: Array) -> void:
	_parts = parts
	_show()


## Number of placed model instances (tests).
func part_count() -> int:
	return get_child_count()


func _show() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	for part: Array in _parts:
		_add(str(part[0]), part[1], bool(part[2]))
		var w := str(part[0]).replace(".glb", "_winter.glb")
		if winter and ResourceLoader.exists(w):
			_add(w, part[1], false)


func _add(path: String, at: Transform3D, free_end: bool) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	inst.transform = at
	for n: Node in inst.find_children("*_fern", "Node3D", true, false):
		(n as Node3D).visible = false
	if free_end:
		for n: Node in inst.find_children("*_knicklasche", "Node3D", true, false):
			(n as Node3D).visible = false
	add_child(inst)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _parts.is_empty():
		return
	_wait = INTERVAL
	var w: Variant = RenderingServer.global_shader_parameter_get(&"weather")
	var snowy := (w as Vector4).y >= SNOW_FROM if w is Vector4 else false
	if snowy != winter:
		winter = snowy
		_show()
