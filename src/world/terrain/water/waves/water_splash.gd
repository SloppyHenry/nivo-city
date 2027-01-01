class_name WaterSplash
extends Node3D
## Drops thrown up when something goes into the water or comes up again, and a few small ones
## at arm strokes: a small pool of one-shot particle bursts, never a lasting fountain. Fed by
## [WaterQuery.bodies]; animals do not report strokes, theirs are guessed every
## [constant LOOK_S] s.

## Bursts in the pool at the full and simple level.
const POOL_FULL := 6
const POOL_SIMPLE := 3
const DROPS_FULL := 28
const DROPS_SIMPLE := 12
const LOOK_S := 0.15
## A swimmer throws small drops this often (s), from this depth (m) and speed (m/s) on.
const STROKE_S := 0.6
const STROKE_DEEP := 0.7
const STROKE_SPEED := 0.3
## Only near the camera (m).
const REACH := 45.0

var _pool: Array[GPUParticles3D] = []
var _next := 0
var _look := 0.0
## Body id -> seconds until the next stroke.
var _strokes := {}


func _ready() -> void:
	var full := WaveField._full()
	for i: int in POOL_FULL if full else POOL_SIMPLE:
		var p := _burst(DROPS_FULL if full else DROPS_SIMPLE)
		add_child(p)
		_pool.append(p)
	CityMirror.leave_out(self)
	WaterQuery.bodies.entered.connect(_on_entered)
	WaterQuery.bodies.dived.connect(_on_dived)
	WaterQuery.bodies.stroked.connect(_on_stroked)


static func _burst(amount: int) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.25
	m.direction = Vector3.UP
	m.spread = 32.0
	m.initial_velocity_min = 1.6
	m.initial_velocity_max = 4.2
	m.gravity = Vector3(0.0, -9.8, 0.0)
	m.scale_min = 0.5
	m.scale_max = 1.2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var c := NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.45)
	mat.albedo_color = Color(c, 0.55)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.045, 0.07)
	quad.material = mat
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.85
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.process_material = m
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 5, 6))
	return p


## Throws drops at [param pos]: [param share] 0..1 of a full burst, [param lift] scales height.
func splash(pos: Vector3, share: float, lift := 1.0) -> void:
	if _pool.is_empty() or not _near(pos):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.global_position = pos
	p.amount_ratio = clampf(share, 0.05, 1.0)
	p.speed_scale = 1.0
	var m := p.process_material as ParticleProcessMaterial
	m.initial_velocity_max = 4.2 * clampf(lift, 0.4, 1.6)
	m.initial_velocity_min = m.initial_velocity_max * 0.4
	p.restart()


func _near(pos: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	return cam == null or cam.global_position.distance_to(pos) < REACH


func _on_entered(body: Object, pos: Vector3, velocity: Vector3) -> void:
	var size := WaveSources.size_of(body)
	var fall := maxf(-velocity.y, 0.0)
	var flat := Vector2(velocity.x, velocity.z).length()
	if fall < 1.0 and flat < 1.5:
		return
	var share := clampf((fall * 0.18 + flat * 0.08) * size * 0.5, 0.15, 1.0)
	splash(Vector3(pos.x, _level_at(pos), pos.z), share, 0.6 + fall * 0.12)


func _on_dived(body: Object, under: bool, pos: Vector3) -> void:
	var share := 0.35 if under else 0.25
	splash(Vector3(pos.x, _level_at(pos), pos.z), share * WaveSources.size_of(body), 0.6)


func _on_stroked(_body: Object, pos: Vector3, strength: float) -> void:
	pos.y = WaterQuery.surface_at(pos, pos.y)
	splash(pos, 0.06 + 0.14 * strength, 0.25 + 0.2 * strength)


static func _level_at(pos: Vector3) -> float:
	var w := WaterQuery.at(pos)
	return WaterQuery.surface_at(pos, w.level) if w.wet() else pos.y


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0:
		return
	_look = LOOK_S
	var seen := {}
	for e: WaterOccupants.Entry in WaterQuery.bodies.entries():
		if WaveSources.is_car(e.body) or e.under or e.strokes or e.immersion < STROKE_DEEP:
			continue
		var v := Vector2(e.velocity.x, e.velocity.z).length()
		if v < STROKE_SPEED:
			continue
		var id := e.body.get_instance_id()
		seen[id] = true
		var t := float(_strokes.get(id, randf() * STROKE_S)) - LOOK_S
		if t <= 0.0:
			t = WaveSources.stroke_period(v)
			var side := Vector3(e.velocity.z, 0.0, -e.velocity.x).normalized() * 0.35
			side *= 1.0 if randf() < 0.5 else -1.0
			splash(
				Vector3(e.pos.x, WaterQuery.surface_at(e.pos, e.level), e.pos.z) + side, 0.12, 0.35
			)
		_strokes[id] = t
	for id: int in _strokes.keys():
		if not seen.has(id):
			_strokes.erase(id)
