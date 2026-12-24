class_name BoatTrail
extends Node3D
## Churned water behind the screw of a moving boat: a band on the water that stays some seconds,
## widens and breaks into flakes. Independent of the wave field, so it holds far from the player.
## Boats need only report themselves and carry [constant WaveHull.META].

## Life of the trail (s), time between two points, widening (times the beam) at its end.
const LIFE := 6.0
const EVERY := 0.15
const WIDEN := 2.2
const FROM_SPEED := 0.8
## Spray at the stern from this speed (m/s), at most every SPRAY_S.
const SPRAY_SPEED := 5.0
const SPRAY_S := 0.35
const REACH := 120.0
const LIFT := 0.04

## Body id -> trail: points (x, z, half width, born) of the stern path, oldest first.
var trails := {}
var _splash: WaterSplash
var _since := {}
var _spray := {}
var _mesh := ImmediateMesh.new()
var _clock := 0.0
var _levels := {}


func _init(splash: WaterSplash = null) -> void:
	_splash = splash


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	CityMirror.leave_out(self)


static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/terrain/water/waves/boat_trail.gdshader") as Shader
	m.set_shader_parameter(&"foam", NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.55))
	return m


func _process(delta: float) -> void:
	_clock += delta
	step(delta, WaterQuery.bodies.entries(), _clock)
	_draw_bands()


## Adds stern points of moving hulls among [param entries] and drops old points.
func step(delta: float, entries: Array, now: float) -> void:
	for e: WaterOccupants.Entry in entries:
		var hull := WaveHull.of(e.body)
		if hull == Vector3.ZERO or e.under:
			continue
		var id := e.body.get_instance_id()
		var v := Vector2(e.velocity.x, e.velocity.z).length()
		_since[id] = float(_since.get(id, 0.0)) + delta
		if v < FROM_SPEED or float(_since[id]) < EVERY:
			continue
		_since[id] = 0.0
		var dir := WaveHull.heading(e.body, e.velocity)
		var at := Vector2(e.pos.x, e.pos.z) - dir * hull.x * 0.5
		var band: Array = trails.get(id, [])
		band.append(Vector4(at.x, at.y, hull.y * 0.3, now))
		trails[id] = band
		_spray_at(id, e, v, at)
	for id: int in trails.keys():
		var band: Array = trails[id]
		while not band.is_empty() and now - (band[0] as Vector4).w > LIFE:
			band.pop_front()
		if band.is_empty():
			trails.erase(id)


## Half width of a point of [param band] at age [param age] s: widens over its life.
static func width(half: float, age: float) -> float:
	return half * lerpf(1.0, WIDEN, clampf(age / LIFE, 0.0, 1.0))


func _spray_at(id: int, e: WaterOccupants.Entry, v: float, at: Vector2) -> void:
	_spray[id] = float(_spray.get(id, 0.0)) - EVERY
	if _splash == null or v < SPRAY_SPEED or float(_spray[id]) > 0.0:
		return
	_spray[id] = SPRAY_S
	var share := clampf((v - SPRAY_SPEED) / 8.0 + 0.25, 0.25, 0.7)
	_splash.splash(Vector3(at.x, e.level, at.y), share, 0.6)


func _draw_bands() -> void:
	_mesh.clear_surfaces()
	var eye := get_viewport().get_camera_3d()
	for id: int in trails:
		var band: Array = trails[id]
		if band.size() < 2:
			continue
		var y := _level_of(id)
		if eye != null:
			var p := band[band.size() - 1] as Vector4
			if eye.global_position.distance_to(Vector3(p.x, y, p.y)) > REACH:
				continue
		_strip(band, y)


func _strip(band: Array, y: float) -> void:
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in band.size():
		var p := band[i] as Vector4
		var q := band[mini(i + 1, band.size() - 1)] as Vector4
		var o := band[maxi(i - 1, 0)] as Vector4
		var along := Vector2(q.x - o.x, q.y - o.y).normalized()
		var side := Vector2(-along.y, along.x) * width(p.z, _clock - p.w)
		var fade := 1.0 - clampf((_clock - p.w) / LIFE, 0.0, 1.0)
		for k: float in [-1.0, 1.0]:
			_mesh.surface_set_color(Color(k * 0.5 + 0.5, fade, 0, 1))
			_mesh.surface_add_vertex(Vector3(p.x + side.x * k, y + LIFT, p.y + side.y * k))
	_mesh.surface_end()


## Water level under the body with trail [param id] (its last report), for the band height.
func _level_of(id: int) -> float:
	for e: WaterOccupants.Entry in WaterQuery.bodies.entries():
		if e.body != null and e.body.get_instance_id() == id:
			_levels[id] = e.level
	return float(_levels.get(id, 0.0))
