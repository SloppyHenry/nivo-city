class_name WorksPieces
extends Node3D
## Scene instances of the modelled water structure parts ([WorksModels]). Snow (like
## [KitModels]) adds the `_winter` twins at the same place. Only the near models are shown;
## the kink flap (`*_knicklasche`) is hidden at the free ends of a line.

## Snow cover from which the winter twins stand (like the first tree snow stage).
const SNOW_FROM := 0.4
## Seconds between looks at the weather.
const INTERVAL := 2.0
## Emission of the glowing edge (materials named `glow`) is scaled by this factor so the line
## stays cyan near the camera instead of burning out to white. Colour stays as modelled.
const GLOW_DIM := 0.15

## Dimmed copies per model file: {path: {original material: copy}}, made once and shared by
## all instances, so the imported materials (maybe used elsewhere) stay untouched.
static var _dimmed := {}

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
	_dim_glow(path, inst)
	for n: Node in inst.find_children("*_fern", "Node3D", true, false):
		(n as Node3D).visible = false
	if free_end:
		for n: Node in inst.find_children("*_knicklasche", "Node3D", true, false):
			(n as Node3D).visible = false
	add_child(inst)


func _dim_glow(path: String, inst: Node3D) -> void:
	if not _dimmed.has(path):
		_dimmed[path] = {}
	var copies: Dictionary = _dimmed[path]
	for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or not m.emission_enabled or not m.resource_name.contains("glow"):
				continue
			if not copies.has(m):
				var c := m.duplicate() as BaseMaterial3D
				c.emission_energy_multiplier = m.emission_energy_multiplier * GLOW_DIM
				copies[m] = c
			mi.set_surface_override_material(i, copies[m])


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _parts.is_empty():
		return
	_wait = INTERVAL
	# Snow cover from the weather view (the global shader parameter cannot be read back
	# outside the editor).
	var view := get_tree().get_first_node_in_group(WeatherView.GROUP) as WeatherView
	var snowy := view != null and float(view.now.get("schneedecke", 0.0)) >= SNOW_FROM
	if snowy != winter:
		winter = snowy
		_show()
