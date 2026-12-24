class_name UnderwaterHaze
extends MeshInstance3D
## Dark haze in front of a camera while it is below the water surface ([WaterQuery]). Hangs
## under the camera; replaced by the real underwater look later.

const SHADER := preload("res://src/world/terrain/water/underwater_haze.gdshader")
## Distance of the quad in front of the camera (just past the near plane).
const AHEAD := 0.06
## Lighter than the surface, so a figure stands out against the haze.
const LIFT := 0.2


## Hangs a haze under [param cam]; it switches itself on and off.
static func attach(cam: Camera3D) -> UnderwaterHaze:
	var h := UnderwaterHaze.new()
	h.name = "Unterwasser"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	h.mesh = quad
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"tint", NeonPalette.WATER.lightened(LIFT))
	h.material_override = mat
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.position = Vector3(0.0, 0.0, -AHEAD)
	h.visible = false
	cam.add_child(h)
	return h


func _process(_delta: float) -> void:
	var cam := get_parent() as Camera3D
	if cam == null:
		return
	var p := cam.global_position
	var s := WaterQuery.at(p)
	var orbit := cam as OrbitCamera
	visible = s.wet() and p.y < s.level and not (orbit != null and orbit.enclosed)
