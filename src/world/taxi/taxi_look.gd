class_name TaxiLook
extends RefCounted
## What makes a car a taxi: the model, the neon yellow paint and the lit sign on the roof.
## Display only.

const TYPE: StringName = &"car_city_taxi"
const COLOR := NeonPalette.NEON_YELLOW
## Roof sign in m and its distance above the roof.
const SIGN := Vector3(0.7, 0.22, 0.3)
const SIGN_LIFT := 0.1
## Beyond this (m) the lettering is smaller than a pixel.
const TEXT_END := 200.0


## A parked taxi: the GLB with wheels, without its own lights, posed on the road.
static func parked(road: RoadHeight, at: Vector2, yaw: float) -> Node3D:
	var car := Node3D.new()
	car.name = "Taxi"
	var parts := PlayerCarModel.new()
	parts.build(car, COLOR, TYPE)
	for light: Light3D in car.find_children("*", "Light3D", true, false):
		light.visible = false
	_stage(parts)
	dress(car, parts.model)
	place(car, road, at, yaw)
	return car


## Same distance stages as the cars in traffic ([method Vehicle.setup]): all parts close by, then
## only the model's coarse part.
static func _stage(parts: PlayerCarModel) -> void:
	var far := GlbMeta.find_part(parts.scene, "_fern")
	if far == null:
		return
	var from := parts.model.far_from_m
	for part: GeometryInstance3D in parts.scene.find_children(
		"*", "GeometryInstance3D", true, false
	):
		# The interior already ends nearer.
		if part.visibility_range_end <= 0.0:
			part.visibility_range_end = from
	far.visible = true
	var coarse: Array[Node] = [far]
	coarse.append_array(far.find_children("*", "GeometryInstance3D", true, false))
	for node: Node in coarse:
		var part := node as GeometryInstance3D
		if part != null:
			VisibilityFade.apply(part, VisibilityFade.CAR_END, VisibilityFade.CAR_FADE)
			part.visibility_range_begin = from


## Puts the roof sign on [param car] of [param model].
static func dress(car: Node3D, model: VehicleModels.Model) -> void:
	var height := roof_y(car)
	if is_nan(height):
		height = 1.4 if model == null else model.hoehe_m
	var sign := MeshInstance3D.new()
	sign.name = "TaxiSchild"
	var box := BoxMesh.new()
	box.size = SIGN
	sign.mesh = box
	sign.material_override = glow(COLOR)
	sign.position = Vector3(0.0, height + SIGN_LIFT, -0.1)
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var label := Label3D.new()
	label.text = "TAXI"
	label.font_size = 28
	label.pixel_size = 0.006
	label.modulate = NeonPalette.SIGN_PANEL
	label.visibility_range_end = TEXT_END
	label.position = Vector3(0.0, 0.0, SIGN.z * 0.5 + 0.01)
	sign.add_child(label)
	var back := label.duplicate() as Label3D
	back.position.z = -label.position.z
	back.rotation.y = PI
	sign.add_child(back)
	car.add_child(sign)


## Top of the car body's meshes in [param car]'s space (the roof); NAN without meshes.
static func roof_y(car: Node3D) -> float:
	var top := NAN
	for mesh: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var xf := mesh.transform
		var up := mesh.get_parent() as Node3D
		while up != null and up != car:
			xf = up.transform * xf
			up = up.get_parent() as Node3D
		var box := xf * mesh.get_aabb()
		top = box.end.y if is_nan(top) else maxf(top, box.end.y)
	return top


## Poses [param car] at [param at] facing [param yaw] on the road surface (flat without one).
static func place(
	car: Node3D, road: RoadHeight, at: Vector2, yaw: float, near: float = INF
) -> void:
	car.position = Vector3(at.x, 0.0, at.y)
	car.rotation = Vector3(0.0, yaw, 0.0)
	if road == null:
		return
	var pose := CarPose.solve(road, at, yaw, near)
	car.position.y = pose.x
	car.rotation = Vector3(pose.y, yaw, pose.z)


static func glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	return mat
