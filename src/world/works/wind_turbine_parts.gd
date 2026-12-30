class_name WindTurbineParts
extends RefCounted
## Pieces a [WindTurbine] is put together from: meshes of the model, the solid hull, the sound.


## Part [param part] of the model, shown between [param from] and [param to] metres; parts of
## the rotor have their origin in its middle.
static func mesh(
	root: Node3D, part: String, holder: Node3D, from: float, to: float
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part
	var found := root.find_children("*_" + part, "MeshInstance3D", true, false)
	if not found.is_empty():
		mi.mesh = (found[0] as MeshInstance3D).mesh
		InteriorLook.apply(mi)
	mi.visibility_range_begin = from
	mi.visibility_range_end = to
	holder.add_child(mi)
	return mi


## The invisible hull of the nacelle: floors, walls, machines and the railing on the roof.
static func hull(root: Node3D, part: String) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Huelle"
	body.sync_to_physics = false
	var found := root.find_children("*_" + part, "MeshInstance3D", true, false)
	if found.is_empty():
		return body
	var shape := (found[0] as MeshInstance3D).mesh.create_trimesh_shape()
	shape.backface_collision = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body


## The sound of a rotor turning at [param speed] below [param top], [param far] metres away;
## returns its [param voice], null while there is nothing to hear.
static func sound(
	voice: AudioStreamPlayer3D, top: Node3D, far: float, speed: float
) -> AudioStreamPlayer3D:
	if far > WorksTones.WIND_M or speed < 0.05:
		if voice != null:
			voice.queue_free()
		return null
	if voice == null:
		voice = AudioStreamPlayer3D.new()
		voice.stream = WorksTones.tone("windrad")
		voice.bus = &"SFX"
		voice.unit_size = 14.0
		voice.max_distance = WorksTones.WIND_M
		voice.position = WindTurbine.HUB
		top.add_child(voice)
		voice.play()
	voice.volume_db = WorksTones.loudness("windrad") + linear_to_db(clampf(speed, 0.05, 1.0))
	voice.pitch_scale = 0.7 + 0.3 * speed
	return voice
