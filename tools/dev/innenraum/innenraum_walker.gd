class_name InnenraumWalker
extends CharacterBody3D
## Simple test figure for the interior scene: capsule, WASD relative to the
## camera, jump, camera on a SpringArm (clamps at walls). Not game code.

const SPEED := 3.0
const JUMP := 4.0
const GRAVITY := 12.0
const TURN := 2.0

## Walking without input (measuring run): target in world coordinates, INF = none.
var goal := Vector3.INF
## Angehalten (Aufzugfahrt, Blende).
var frozen := false
var arm: SpringArm3D = null
var camera: Camera3D = null


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NEON_CYAN
	mat.emission_enabled = true
	mat.emission = NeonPalette.NEON_CYAN
	mat.emission_energy_multiplier = 0.15
	mesh.material = mat
	body.mesh = mesh
	body.position.y = 0.85
	add_child(body)
	floor_snap_length = 0.4
	_add_camera()


func _add_camera() -> void:
	arm = SpringArm3D.new()
	arm.position.y = 1.35
	arm.spring_length = 2.6
	arm.rotation_degrees.x = -12.0
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	arm.shape = probe
	arm.add_excluded_object(get_rid())
	add_child(arm)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	arm.add_child(camera)
	camera.current = true


func at_goal() -> bool:
	return goal == Vector3.INF


func _physics_process(delta: float) -> void:
	if frozen:
		velocity = Vector3.ZERO
		return
	if goal != Vector3.INF:
		_steer()
		return
	var input := Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	if Input.is_key_pressed(KEY_A):
		input.x = -1.0
	if Input.is_key_pressed(KEY_D):
		input.x = 1.0
	if Input.is_key_pressed(KEY_W):
		input.y = -1.0
	if Input.is_key_pressed(KEY_S):
		input.y = 1.0
	if Input.is_key_pressed(KEY_Q):
		rotation.y += TURN * delta
	if Input.is_key_pressed(KEY_E):
		rotation.y -= TURN * delta
	var dir := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	velocity.y -= GRAVITY * delta
	if is_on_floor() and Input.is_key_pressed(KEY_SPACE):
		velocity.y = JUMP
	move_and_slide()


## Currently walking toward [member goal] and turning to face it.
func _steer() -> void:
	var to := goal - global_position
	to.y = 0.0
	if to.length() < 0.3:
		goal = Vector3.INF
		velocity = Vector3.ZERO
		return
	var dir := to.normalized()
	rotation.y = atan2(-dir.x, -dir.z)
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	velocity.y -= GRAVITY * get_physics_process_delta_time()
	move_and_slide()
