class_name WaterImpact
extends Node3D
## Something heavy or fast hits the water ([member WaterQuery.bodies]): a column of blocky drops,
## a crown around it and a ring of foam running outwards. Whoever comes out of the water drips
## for a while. A fixed pool, nothing is built during play but the few drips.

## A figure makes a fountain from this speed of the impact (m/s), a car from this one.
const FROM := 5.0
const FROM_CAR := 1.5
## Impact (m/s) of a full fountain, and how high its drops fly (m/s).
const FULL_AT := 12.0
const UP := 9.5
## A car throws so many times the drops of a figure, out of its whole length (m, half), this much
## higher and wider; the drops stay as small.
const CAR_DROPS := 4.0
const CAR_REACH := 1.5
const CAR_UP := 1.25
const POOL_FULL := 3
const POOL_SIMPLE := 1
## Only near the camera (m).
const REACH := 90.0
## Nearer to the camera than this (m) no drop is seen; they fade in behind it.
const CLEAR := 1.6
## Clothes drip this long (s), at most this many at once.
const DRIP_S := 9.0
const DRIPS := 4


## One fountain: column, crown and foam ring.
class Fountain:
	extends Node3D
	var column: GPUParticles3D
	var crown: GPUParticles3D
	var ring: GPUParticles3D


var _pool: Array[Fountain] = []
## The fountain of cars.
var _big: Fountain = null
var _next := 0
var _dripping := 0


func _ready() -> void:
	var full := WaveField._full()
	for i: int in POOL_FULL if full else POOL_SIMPLE:
		var f := _fountain(1.0 if full else 0.4)
		add_child(f)
		_pool.append(f)
	_big = _fountain(CAR_DROPS * (1.0 if full else 0.4))
	for p: GPUParticles3D in [_big.column, _big.crown, _big.ring]:
		p.visibility_aabb = AABB(Vector3(-14, -3, -14), Vector3(28, 20, 28))
	(_big.column.process_material as ParticleProcessMaterial).spread = 24.0
	add_child(_big)
	CityMirror.leave_out(self)
	WaterQuery.bodies.entered.connect(_on_entered)
	WaterQuery.bodies.left.connect(_on_left)


static func _fountain(share: float) -> Fountain:
	var f := Fountain.new()
	f.column = _source(int(46 * share), 1.9, 0.11, 13.0)
	f.crown = _source(int(60 * share), 1.3, 0.075, 58.0)
	f.ring = _source(int(64 * share), 2.4, 0.16, 180.0)
	var m := f.ring.process_material as ParticleProcessMaterial
	m.direction = Vector3.RIGHT
	m.flatness = 1.0
	m.gravity = Vector3.ZERO
	m.damping_min = 1.1
	m.damping_max = 1.6
	(f.ring.draw_pass_1 as BoxMesh).size.y = 0.03
	for p: GPUParticles3D in [f.column, f.crown, f.ring]:
		f.add_child(p)
	return f


static func _source(amount: int, life: float, size: float, spread: float) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.direction = Vector3.UP
	m.spread = spread
	m.gravity = Vector3(0.0, -9.8, 0.0)
	m.scale_min = 0.4
	m.scale_max = 1.3
	m.angle_min = 0.0
	m.angle_max = 90.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.7))
	shrink.add_point(Vector2(0.2, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var curve := CurveTexture.new()
	curve.curve = shrink
	m.scale_curve = curve
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 4)
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = false
	p.process_material = m
	p.draw_pass_1 = drop(size)
	p.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 12, 16))
	return p


## Cube drop in the colour of the other splashes ([WaterSplash]).
static func drop(size: float) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.45), 0.6)
	# Right in front of the camera a small cube would fill the picture.
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = CLEAR
	mat.distance_fade_max_distance = CLEAR * 2.5
	box.material = mat
	return box


## Throws up a fountain at [param at] (on the surface), [param share] 0..1, as wide as
## [param size] (figure = 1).
func burst(at: Vector3, share: float, size: float) -> void:
	if _pool.is_empty() or not _near(at):
		return
	var f := _pool[_next]
	_next = (_next + 1) % _pool.size()
	f.global_position = at
	var up := UP * sqrt(share)
	_go(f.column, share, 0.18 * size, up)
	_go(f.crown, share, 0.34 * size, up * 0.55)
	_go(f.ring, share, 0.4 * size, 1.2 + 1.5 * sqrt(size) * share)


## The same for a car: high, broad and with a wide ring of foam.
func burst_car(at: Vector3, share: float) -> void:
	if _big == null or not _near(at):
		return
	_big.global_position = at
	var up := UP * CAR_UP * sqrt(share)
	_go(_big.column, share, CAR_REACH * 0.7, up)
	_go(_big.crown, share, CAR_REACH, up * 0.7)
	_go(_big.ring, share, CAR_REACH, 3.0 + 3.5 * share)


static func _go(p: GPUParticles3D, share: float, radius: float, speed: float) -> void:
	var m := p.process_material as ParticleProcessMaterial
	m.emission_sphere_radius = radius
	m.initial_velocity_max = speed
	m.initial_velocity_min = speed * 0.45
	p.amount_ratio = clampf(0.35 + share * 0.65, 0.0, 1.0)
	p.restart()


func _near(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	return cam == null or cam.global_position.distance_to(at) < REACH


func _on_entered(body: Object, pos: Vector3, velocity: Vector3) -> void:
	var car := WaveSources.is_car(body)
	var hit := velocity.length() if car else maxf(-velocity.y, 0.0)
	var w := WaterQuery.at(pos)
	if hit < (FROM_CAR if car else FROM) or not w.wet() or w.depth < 0.8:
		return
	var at := Vector3(pos.x, WaterQuery.surface_at(pos, w.level) + 0.03, pos.z)
	var share := clampf(hit / FULL_AT, 0.15, 1.0)
	if car:
		burst_car(at, maxf(share, 0.35))
	else:
		burst(at, share, WaveSources.size_of(body))


## Out of the water: [param body] drips (figures and pets, not boats and cars).
func _on_left(body: Object, _pos: Vector3) -> void:
	var node := body as Node3D
	if node == null or not node.is_inside_tree() or _dripping >= DRIPS:
		return
	if WaveSources.is_car(body) or WaveHull.of(body) != Vector3.ZERO or node.has_node(^"Tropfen"):
		return
	if not _near(node.global_position):
		return
	_dripping += 1
	var p := _source(14, 0.5, 0.03, 20.0)
	p.name = "Tropfen"
	p.one_shot = false
	p.explosiveness = 0.0
	p.position.y = 0.75 * minf(WaveSources.size_of(body), 1.0)
	var m := p.process_material as ParticleProcessMaterial
	m.emission_sphere_radius = 0.24
	m.initial_velocity_max = 0.1
	node.add_child(p)
	p.emitting = true
	p.tree_exited.connect(func() -> void: _dripping -= 1)
	# A tween of the drops themselves: it ends with them when the figure goes first.
	var t := p.create_tween()
	t.tween_property(p, ^"amount_ratio", 0.1, DRIP_S)
	t.tween_callback(p.queue_free)
