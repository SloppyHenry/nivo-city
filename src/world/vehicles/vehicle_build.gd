class_name VehicleBuild
extends RefCounted
## Sizes of a vehicle model for the driving data in Rust ([code]Spec[/code]: length,
## width, wheelbase, track) and the road heights under its four wheels.

## Track of a model without wheels (m).
const TRACK_FALLBACK: float = 1.6

## The models' eye point touches the headrest: this far (m) in front of it the view is free.
const HEADREST := 0.08


## Length, width, wheelbase and track (m) of [param m]; an average car without a model.
static func size(m: VehicleModels.Model) -> PackedFloat32Array:
	if m == null:
		return PackedFloat32Array([4.1, 1.9, 2.6, TRACK_FALLBACK])
	return PackedFloat32Array([m.laenge_m, m.breite_m, m.radstand_m, track(m)])


## Track (m): distance between the left and right wheel centres.
static func track(m: VehicleModels.Model) -> float:
	var half := 0.0
	for p: Vector3 in m.rad_pos:
		half = maxf(half, absf(p.x))
	return 2.0 * half if half > 0.1 else TRACK_FALLBACK


## Road heights under the wheels of a car at [param at] (xz) facing [param yaw]: front +x,
## front -x, rear +x, rear -x (the order of [CarPose]). [param near] picks the level.
static func ground(
	road: RoadHeight, m: VehicleModels.Model, at: Vector2, yaw: float, near: float
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if road == null:
		return out
	var base := (m.radstand_m if m != null else 2.6) * 0.5
	var side := (track(m) if m != null else TRACK_FALLBACK) * 0.5
	var f := Vector2(sin(yaw), cos(yaw)) * base
	var s := Vector2(cos(yaw), -sin(yaw)) * side
	for p: Vector2 in [at + f + s, at + f - s, at - f + s, at - f - s]:
		var y := road.height_at(p.x, p.y, near)
		out.append(road.ground_at(p.x, p.y) if is_nan(y) else y)
	return out


## Driver's eye in the car frame from the GLB extra `auge_fahrer_m` of [param scene] (the
## model's own seat), nudged by the type's `eye` from the driving data; INF without one.
static func eye(scene: Node3D, nudge: Vector3 = Vector3.ZERO) -> Vector3:
	if scene == null:
		return Vector3.INF
	var raw: Variant = GlbMeta.json_extra(scene, &"auge_fahrer_m")
	if not raw is Array or (raw as Array).size() < 3:
		return Vector3.INF
	# The model's x points to the driver's side; the nudge is x right, y up, z forward.
	var from_seat := Vector3(-nudge.x, nudge.y, nudge.z + HEADREST)
	return VehicleModels.to_car(GlbMeta.to_godot(raw as Array)) + from_seat


## Driving data of [param typ] from Rust ([code]CarDynamicsNative.spec_of[/code]); {} without.
static func spec(typ: StringName) -> Dictionary:
	if not ClassDB.class_exists(CarPhysics.NATIVE):
		return {}
	return ClassDB.class_call_static(CarPhysics.NATIVE, &"spec_of", String(typ))
