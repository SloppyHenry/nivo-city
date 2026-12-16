class_name SignWash
extends RefCounted
## Colored light wash of neon signs on the facade behind them: one additive
## quad per sign on the masonry, fading out toward its edge. Pure builder.

const SHADER: Shader = preload("res://assets/shaders/ground_glow.gdshader")
## Strength of the wash (the sign color is already bright).
const OPACITY: float = 0.1
## Gap to the masonry against z-fighting (m).
const GAP: float = 0.04
## Wash size relative to the sign and its minimum (m).
const SPREAD := Vector2(1.8, 2.2)
const MIN_SIZE := Vector2(2.4, 2.4)


## Quarter batch of washes for all specs with a facade; null = none.
static func build(specs: Array[SignSpec], spacing: float) -> QuarterBatchNode:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for s: SignSpec in specs:
		if s.wall_normal == Vector3.ZERO:
			continue
		var w := s.size.z if s.kind == SignSpec.Kind.VERTICAL else s.size.x
		var size := (Vector2(w, s.size.y) * SPREAD).max(MIN_SIZE)
		var basis := NeonSigns.sign_basis(s.wall_normal).scaled_local(Vector3(size.x, size.y, 1.0))
		var at := Vector3(s.wall.x, s.center.y, s.wall.z) + s.wall_normal * GAP
		transforms.append(Transform3D(basis, at))
		colors.append(s.color)
	if transforms.is_empty():
		return null
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"opacity", OPACITY)
	var node := QuarterBatchNode.build(
		"SignWash",
		QuadMesh.new(),
		transforms,
		colors,
		QuarterBatchNode.EMPTY_CUSTOMS,
		mat,
		spacing,
		QuarterBatchNode.ROLE_GLOW
	)
	node.disable_shadows()
	return node
