class_name UmbrellaProp
extends MeshInstance3D
## An opened voxel umbrella over a citizen's head. It follows the hand
## ([member hand]) but stays upright, so the walk cycle doesn't swing it about.

## Voxel edge length (m), canopy radius in voxels and pole length (m).
const VOXEL := 0.08
const RADIUS := 6
const POLE := 1.5
## Canopy underside above the hand, and the gap kept above hair and hats (m).
const LIFT := 1.05
const CLEARANCE := 0.12

static var _meshes: Dictionary[int, ArrayMesh] = {}

var hand: Node3D
## Top of the figure with hair or hat (m above its feet; < 0 = not measured yet).
var head_top := -1.0


func _init(color_index: int) -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = build(posmod(color_index, NeonPalette.UMBRELLAS.size()))


func _process(_delta: float) -> void:
	if hand == null or not is_inside_tree() or not visible:
		return
	var at := hand.global_position
	var parent := get_parent() as Node3D
	var yaw := 0.0
	if parent != null:
		yaw = parent.global_basis.get_euler().y
		# Raise the whole umbrella when the canopy would touch hair or a hat.
		var lowest := parent.global_position.y + maxf(head_top, 1.8) + CLEARANCE - LIFT
		at.y = maxf(at.y, lowest)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


## Stepped dome plus pole; one mesh per color, shared by all umbrellas.
static func build(index: int) -> ArrayMesh:
	if _meshes.has(index):
		return _meshes[index]
	var out := ArrayMesh.new()
	var canopy := SurfaceTool.new()
	canopy.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cell := BoxMesh.new()
	cell.size = Vector3(VOXEL, VOXEL * 0.6, VOXEL)
	for x: int in range(-RADIUS, RADIUS + 1):
		for z: int in range(-RADIUS, RADIUS + 1):
			var r := sqrt(float(x * x + z * z))
			if r > RADIUS + 0.3:
				continue
			# Dome: higher in the middle, the rim hangs down.
			var y := LIFT + 0.22 * (1.0 - pow(r / RADIUS, 2.0))
			canopy.append_from(cell, 0, Transform3D(Basis(), Vector3(x * VOXEL, y, z * VOXEL)))
	canopy.commit(out)
	out.surface_set_material(0, _material(NeonPalette.UMBRELLAS[index]))
	var pole := SurfaceTool.new()
	pole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stick := BoxMesh.new()
	stick.size = Vector3(0.025, POLE, 0.025)
	pole.append_from(stick, 0, Transform3D(Basis(), Vector3(0, LIFT - POLE * 0.5 + 0.2, 0)))
	pole.commit(out)
	out.surface_set_material(1, _material(NeonPalette.UMBRELLA_POLE))
	_meshes[index] = out
	return out


static func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.45
	return mat
