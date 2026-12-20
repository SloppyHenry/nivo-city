class_name VehicleBeamVolumes
extends MultiMeshInstance3D
## The low beam of all AI cars as light volumes, one box per car.
##
## Each box sits rigidly in the car frame in front of the two headlamps. The
## shader (vehicle_beam_volume.gdshader) lights whatever surface lies inside
## the box: road, kerb, sidewalk, walls and trees, facing surfaces brighter.

const SHADER: Shader = preload("res://assets/shaders/vehicle_beam_volume.gdshader")

## Box size in m (width, height, length) and how far it reaches below the
## road; must match the shader uniforms box_size and box_drop.
const SIZE := Vector3(14.0, 6.0, 18.0)
const DROP: float = 0.6
## Opacity and energy of the light (kept gentle so additive beams never blow out snow or cars).
const OPACITY: float = 0.22
const ENERGY: float = 0.65
const HALF: float = 0.5


## The box in the car frame: back side at the lamps [param front] m ahead.
static func volume_local(front: float = VehicleLights.LAMP_FRONT) -> Transform3D:
	var center := Vector3(0.0, SIZE.y * HALF - DROP, front + SIZE.z * HALF)
	return Transform3D(Basis.from_scale(SIZE), center)


## Builds the batch: a unit box with instance colors and data.
func setup() -> void:
	name = "BeamVolumes"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## One box per car in [param cars], set from the car pose every frame.
func update(cars: Array[Vehicle]) -> void:
	var to_local: Transform3D = global_transform.affine_inverse()
	multimesh.instance_count = cars.size()
	for i: int in cars.size():
		var car := cars[i]
		var lamps := VehicleLights.car_lamps(car)
		var t: Transform3D = to_local * car.global_transform * volume_local(lamps.y)
		multimesh.set_instance_transform(i, t)
		multimesh.set_instance_color(i, NeonPalette.HEADLIGHT)
		multimesh.set_instance_custom_data(i, Color(ENERGY, 0.0, OPACITY, lamps.x))
