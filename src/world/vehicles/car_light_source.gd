class_name CarLightSource
extends Node3D
## The lamps of one car that is no AI car (own, other players', taxi) for [CarLight]. Hidden =
## the light is off.

## Strength of the tail lamps, plain and braking, and height of the lamps (m), as in Rust.
const TAIL := 0.35
const BRAKE := 1.0
const HIGH := 0.68
## Bits of [member signs], as in Rust.
const LEFT := 1
const RIGHT := 2
const BLUE := 4

## Half spacing and distance ahead of the headlamps ([method VehicleLights.lamp_layout]).
var lamps := Vector2(VehicleLights.LAMP_HALF, VehicleLights.LAMP_FRONT)
var half_length := VehicleLights.HALF_CAR_LENGTH
var color := NeonPalette.HEADLIGHT
var braking := false
## Indicators and blue light.
var signs := 0


func setup(model: VehicleModels.Model) -> void:
	name = "CarLightSource"
	if model != null:
		lamps = VehicleLights.lamp_layout(model.scheinwerfer_m)
		half_length = 0.5 * model.laenge_m


func _enter_tree() -> void:
	CarLight.add(self)


func _exit_tree() -> void:
	CarLight.remove(self)


func row() -> PackedFloat32Array:
	return pack(global_transform, lamps, half_length, color, braking, signs)


## The lamps the signal bits [param flags] of an AI car ([TrafficCodec]) switch on.
static func signs_of(flags: int) -> int:
	var out := 0
	if flags & (TrafficCodec.HAZARD | TrafficCodec.LEFT) != 0:
		out |= LEFT
	if flags & (TrafficCodec.HAZARD | TrafficCodec.RIGHT) != 0:
		out |= RIGHT
	if flags & TrafficCodec.SIREN != 0:
		out |= BLUE
	return out


## One row as [code]car_light/row.rs[/code] reads it.
static func pack(
	at: Transform3D, p_lamps: Vector2, half: float, p_color: Color, brake: bool, p_signs: int
) -> PackedFloat32Array:
	var ahead := Vector2(at.basis.z.x, at.basis.z.z).normalized()
	var c := p_color.srgb_to_linear()
	var o := at.origin
	var place: Array[float] = [o.x, o.y, o.z, ahead.x, ahead.y, p_lamps.x, p_lamps.y, half, HIGH]
	place.append_array([1.0, BRAKE if brake else TAIL, float(p_signs), c.r, c.g, c.b, 0.0])
	return PackedFloat32Array(place)
