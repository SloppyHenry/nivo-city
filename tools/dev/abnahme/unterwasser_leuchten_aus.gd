extends RefCounted
## Test switch `ohne_leuchten`: sets the near brightening of the look and the glow accents of
## plants, fish and specks to zero, so before and after come from the same machine and run.

const OFF := {&"near_lift": 0.0, &"glow_share": 0.0}


static func tag(args: PackedStringArray) -> String:
	return "_aus" if args.has("ohne_leuchten") else ""


static func apply(root: Node, args: PackedStringArray) -> void:
	if not args.has("ohne_leuchten"):
		return
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		_off(g.material_override)
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		elif g is GPUParticles3D:
			mesh = (g as GPUParticles3D).draw_pass_1
		if mesh != null:
			for i: int in mesh.get_surface_count():
				_off(mesh.surface_get_material(i))
			if mesh is PrimitiveMesh:
				_off((mesh as PrimitiveMesh).material)


static func _off(m: Material) -> void:
	var s := m as ShaderMaterial
	if s == null or s.shader == null:
		return
	for p: StringName in OFF:
		if s.shader.get_code().contains("uniform float " + String(p)):
			s.set_shader_parameter(p, OFF[p])
