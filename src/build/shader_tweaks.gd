class_name ShaderTweaks
extends RefCounted
## Shader values that differ only for a while (working light of the map editor). Switching
## off restores what the material had before, including "not set" (the shader's default).

## Each: {mat, key, value, before}.
var _list: Array[Dictionary] = []
var _on := false


func add(mat: ShaderMaterial, key: StringName, value: Variant) -> void:
	if mat == null:
		return
	var t := {"mat": mat, "key": key, "value": value, "before": null}
	_list.append(t)
	if _on:
		_swap_in(t)


func apply(on: bool) -> void:
	if on == _on:
		return
	_on = on
	for t: Dictionary in _list:
		if on:
			_swap_in(t)
		else:
			(t["mat"] as ShaderMaterial).set_shader_parameter(t["key"], t["before"])


static func _swap_in(t: Dictionary) -> void:
	var mat: ShaderMaterial = t["mat"]
	t["before"] = mat.get_shader_parameter(t["key"])
	mat.set_shader_parameter(t["key"], t["value"])
