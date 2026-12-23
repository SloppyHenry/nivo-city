class_name HomeCeilingPlan
extends Node3D
## The ceilings of the home seen from above while one is chosen in the editor (the real ones
## are hidden there): one plate per room with its texture.

const GAP := 0.05


## Shows the ceilings of [param state] over the rooms of [param areas] at [param height].
func show_rooms(areas: Dictionary, state: Dictionary, height: float) -> void:
	clear()
	var single := state.get("flaechen", {}) as Dictionary
	for r: Dictionary in areas.get("raeume", []):
		if int(r["ebene"]) != 0:
			continue
		var id := str(single.get("decke:r%d" % int(r["nr"]), state.get("decke", "")))
		for q: Array in r["rects"]:
			add_child(_plate(q, id, height))


func clear() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()


static func _plate(q: Array, id: String, height: float) -> MeshInstance3D:
	var lo := Vector2(float(q[0]), float(q[1])) + Vector2.ONE * GAP
	var hi := Vector2(float(q[2]), float(q[3])) - Vector2.ONE * GAP
	var size := (hi - lo).max(Vector2.ONE * 0.01)
	var plane := PlaneMesh.new()
	plane.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3((lo.x + hi.x) * 0.5, height, (lo.y + hi.y) * 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if HomeSurfaceLook.has(id):
		var tile := HomeSurfaceLook.tile(id)
		mat.albedo_texture = HomeSurfaceLook.texture(id)
		mat.albedo_color = HomeSurfaceLook.tint(id)
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.uv1_scale = Vector3(size.x / tile, size.y / tile, 1.0)
		mat.uv1_offset = Vector3(lo.x / tile, lo.y / tile, 0.0)
	else:
		mat.albedo_color = (HomeFurnishing.SURFACES.get(id, [NeonPalette.STONE]) as Array)[0]
	mi.material_override = mat
	return mi
