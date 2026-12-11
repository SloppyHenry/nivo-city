class_name JobGear
extends Node3D
## 3D job props attached to an [Avatar]: broom for `strasse_kehren`, chef hat & apron for
## `pommesbude`, swapped inside a [JobPuff] smoke-and-glitter cloud.

const SWEEP_DURATION := 0.8

var job := ""
var _avatar: Node3D
var _skeleton: Skeleton3D
var _base_config: AvatarConfig
var _broom: Node3D
var _chef_hat: Node3D
var _apron: Node3D
var _sweep_time := 0.0
var _hand_bone := -1
var _head_bone := -1
var _chest_bone := -1


func setup(avatar: Node3D, skeleton: Skeleton3D) -> void:
	_avatar = avatar
	_skeleton = skeleton
	_hand_bone = skeleton.find_bone("RightHand")
	_head_bone = skeleton.find_bone("Head")
	_chest_bone = skeleton.find_bone("Chest")
	_broom = _build_broom()
	_broom.visible = false
	add_child(_broom)
	_chef_hat = _build_chef_hat()
	_chef_hat.visible = false
	add_child(_chef_hat)
	_apron = _build_apron()
	_apron.visible = false
	add_child(_apron)
	set_process(false)


## Switches the figure into [param new_job] ("strasse_kehren", "pommesbude", or "").
func set_job(new_job: String, base_config: AvatarConfig, with_puff: bool = true) -> void:
	_base_config = base_config
	if new_job == job:
		return
	var apply_now := func() -> void:
		job = new_job
		if _avatar != null and _avatar.has_method("apply") and _base_config != null:
			_avatar.apply(JobOutfit.for_job(_base_config, job))
		_broom.visible = job == JobOutfit.SWEEP_JOB
		_chef_hat.visible = job == JobOutfit.FRIES_JOB
		_apron.visible = job == JobOutfit.FRIES_JOB
		set_process(not job.is_empty())
	if with_puff and _avatar != null and _avatar.is_inside_tree():
		JobPuff.spawn(_avatar.get_parent(), _avatar.global_position, apply_now)
	else:
		apply_now.call()


## Triggers a short sweeping swing animation on the broom.
func swing_broom() -> void:
	if job == JobOutfit.SWEEP_JOB:
		_sweep_time = SWEEP_DURATION


func _process(delta: float) -> void:
	if _skeleton == null or _avatar == null:
		return
	if _sweep_time > 0.0:
		_sweep_time = maxf(0.0, _sweep_time - delta)
	if _broom.visible and _hand_bone >= 0:
		var hand_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand_bone)
		var swing := (
			sin((1.0 - _sweep_time / SWEEP_DURATION) * TAU * 2.0) * 0.55
			if _sweep_time > 0.0
			else 0.0
		)
		_broom.global_transform = Transform3D(
			_avatar.global_basis.orthonormalized() * Basis.from_euler(Vector3(0.35, swing, 0.15)),
			hand_xf.origin
		)
	if _chef_hat.visible and _head_bone >= 0:
		var head_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone)
		_chef_hat.global_transform = Transform3D(
			_avatar.global_basis.orthonormalized(), head_xf.origin + Vector3(0.0, 0.34, 0.0)
		)
	if _apron.visible and _chest_bone >= 0:
		var chest_xf := _skeleton.global_transform * _skeleton.get_bone_global_pose(_chest_bone)
		var b := _avatar.global_basis.orthonormalized()
		_apron.global_transform = Transform3D(
			b, chest_xf.origin + b.z * 0.14 - Vector3(0.0, 0.24, 0.0)
		)


static func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	m.material_override = mat
	m.position = pos
	return m


static func _build_broom() -> Node3D:
	var root := Node3D.new()
	root.name = "Broom"
	root.add_child(
		_box(Vector3(0.035, 1.35, 0.035), Vector3(0.0, -0.25, 0.0), Color(0.62, 0.42, 0.22))
	)
	root.add_child(
		_box(Vector3(0.34, 0.07, 0.08), Vector3(0.0, -0.92, 0.0), Color(0.85, 0.38, 0.08))
	)
	root.add_child(
		_box(Vector3(0.36, 0.12, 0.09), Vector3(0.0, -1.0, 0.0), Color(0.95, 0.78, 0.28))
	)
	return root


static func _build_chef_hat() -> Node3D:
	var root := Node3D.new()
	root.name = "ChefHat"
	var white := Color(0.96, 0.96, 0.99)
	root.add_child(_box(Vector3(0.32, 0.1, 0.32), Vector3(0.0, 0.05, 0.0), white))
	root.add_child(_box(Vector3(0.4, 0.22, 0.4), Vector3(0.0, 0.2, 0.0), white))
	return root


static func _build_apron() -> Node3D:
	var root := Node3D.new()
	root.name = "Apron"
	var white := Color(0.94, 0.95, 0.98)
	root.add_child(_box(Vector3(0.32, 0.52, 0.03), Vector3.ZERO, white))
	root.add_child(
		_box(Vector3(0.18, 0.08, 0.04), Vector3(0.0, -0.05, 0.015), NeonPalette.NEON_PINK)
	)
	return root
