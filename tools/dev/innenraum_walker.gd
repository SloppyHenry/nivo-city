class_name InnenraumWalker
extends CharacterBody3D
## Einfache Testfigur für die Innenraum-Szene (GI.6): Kapsel, WASD relativ zur
## Kamera, Sprung, Kamera am SpringArm (klemmt an Wänden). Kein Spielcode.

const SPEED := 3.0
const JUMP := 4.0
const GRAVITY := 12.0
const TURN := 2.0

## Gehen ohne Eingabe (Messlauf): Richtung im Raum der Figur.
var auto_walk := Vector2.ZERO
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
	mat.emission_energy_multiplier = 0.4
	mesh.material = mat
	body.mesh = mesh
	body.position.y = 0.85
	add_child(body)
	floor_snap_length = 0.4
	_add_camera()


func _add_camera() -> void:
	arm = SpringArm3D.new()
	arm.position.y = 1.5
	arm.spring_length = 3.0
	arm.rotation_degrees.x = -20.0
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


func _physics_process(delta: float) -> void:
	var input := auto_walk
	if input == Vector2.ZERO:
		input = Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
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
