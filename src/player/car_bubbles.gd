class_name CarBubbles
extends Node3D
## Air leaving a sinking car: bubbles rising from it and foam where they reach the surface.

const AMOUNT := 26
## The last bubbles come this long (s) after the cabin is full.
const AFTER := 6.0

var _rise: GPUParticles3D
var _foam: GPUParticles3D
var _full_for := 0.0


static func attach(car: Node3D) -> CarBubbles:
	var b := CarBubbles.new()
	b.name = "Blasen"
	b.top_level = true
	car.add_child(b)
	return b


func _ready() -> void:
	_rise = _source(AMOUNT, 1.6, 0.09, Vector3(0.7, 0.3, 1.4))
	_rise.process_material.set(&"gravity", Vector3(0.0, 1.4, 0.0))
	_foam = _source(AMOUNT, 1.1, 0.15, Vector3(1.0, 0.02, 1.7))
	_foam.process_material.set(&"gravity", Vector3.ZERO)


static func _mesh(size: float) -> Mesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.5), 0.5)
	box.material = mat
	return box


func _source(amount: int, life: float, size: float, area: Vector3) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = area
	m.direction = Vector3.UP
	m.spread = 40.0
	m.initial_velocity_min = 0.1
	m.initial_velocity_max = 0.5
	m.scale_min = 0.4
	m.scale_max = 1.3
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.3))
	fade.add_point(Vector2(0.3, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var curve := CurveTexture.new()
	curve.curve = fade
	m.scale_curve = curve
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.process_material = m
	p.draw_pass_1 = _mesh(size)
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-3, -2, -4), Vector3(6, 6, 8))
	add_child(p)
	return p


## Follows the car of [param plunge]: bubbles while water runs in.
func show_for(plunge: CarPlunge) -> void:
	if not is_node_ready():
		return
	_full_for = _full_for + get_physics_process_delta_time() if plunge.flood >= 1.0 else 0.0
	var on := plunge.flood > 0.02 and _full_for < AFTER
	_rise.emitting = on and plunge.roof_under > -0.3
	_foam.emitting = on
	if not on:
		return
	var level := WaterQuery.at(plunge.position).level
	rotation = Vector3(0.0, plunge.turn.x, 0.0)
	global_position = plunge.position + Vector3.UP * 0.9
	if not is_nan(level):
		_foam.global_position = Vector3(
			plunge.position.x,
			WaterQuery.surface_at(plunge.position, level) + 0.03,
			plunge.position.z
		)
