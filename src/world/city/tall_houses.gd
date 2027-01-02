class_name TallHouses
extends RefCounted
## Very tall houses are seen from all over the city. They go by their height, not by a list of
## names, so new houses take part by themselves: in their far stage neon keeps its colour and
## strength, where that of an ordinary house turns into the warm light of windows.

## Height (m) from which a house counts as very tall: about one house in fifteen.
const FROM := 60.0
## Tall, but no houses: the big wheel turns and has stages of its own, bridges are seen whole.
const OTHERS: Array[String] = ["fahrgeschaefte/", "bruecke/"]


static func is_one(key: String, height: float) -> bool:
	return height >= FROM and not OTHERS.any(func(g: String) -> bool: return key.begins_with(g))


## The far stage [param far] of [param key], [param height] m tall, with its neon to be seen.
static func lit(key: String, height: float, far: Mesh) -> Mesh:
	if far == null or not is_one(key, height):
		return far
	for i: int in far.get_surface_count():
		var mat := far.surface_get_material(i) as ShaderMaterial
		if mat != null and mat.shader.resource_path == FarMerger.SHADER_PATH:
			mat.set_shader_parameter(&"keep_neon", 1.0)
	return far
