class_name BoatTrail
extends Node3D
## Churned water behind the screw of a moving boat: a band on the water that stays some seconds,
## widens and breaks into flakes. Independent of the wave field, so it holds far from the player.
## The band always reaches up to the stern as it is drawn now and begins there soft and narrow.
## Boats need only report themselves and carry [constant WaveHull.META].

## Life of the trail (s), time and way (m) between two points at most, widening at its end.
const LIFE := 6.0
const EVERY := 0.15
const SPACING := 0.5
const WIDEN := 2.2
const FROM_SPEED := 0.8
## The band begins under the transom, at this share of the length behind the middle, and grows
## over FRONT m from FRONT_WIDTH of its width and no foam to all of it; between LOOSE.x and
## LOOSE.y m behind the stern it loosens to LOOSE.z of its foam.
const TRANSOM := 0.39
const FRONT := 0.3
const FRONT_WIDTH := 0.75
const LOOSE := Vector3(1.0, 8.0, 0.45)
## Share of the beam the band takes at full power, of that when slow, and the speeds (m/s) of
## no and of full power.
const BEAM := 0.32
const SLOW_WIDTH := 0.5
const POWER := Vector2(1.0, 9.0)
## A way (m) between two points beyond what the speed explains is a jump: a new band begins.
const JUMP := 3.0
## Spray at the stern from this speed (m/s), at most every SPRAY_S.
const SPRAY_SPEED := 5.0
const SPRAY_S := 0.35
const REACH := 120.0
const LIFT := 0.04

## Body id -> trail: points (x, z, half width, born) of the stern path, oldest first.
var trails := {}
## Body id -> the stern now, like a point; only while the boat moves.
var heads := {}
var _splash: WaterSplash
var _since := {}
var _spray := {}
var _mesh := ImmediateMesh.new()
var _clock := 0.0
var _levels := {}
## Body id -> half width at full power (m).
var _full := {}


func _init(splash: WaterSplash = null) -> void:
	_splash = splash


func _ready() -> void:
	process_priority = 100  # after the boats, so the band ends at the stern as drawn
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	CityMirror.leave_out(self)


static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/terrain/water/waves/boat_trail.gdshader") as Shader
	var foam := NeonPalette.WATER_SPARK.lerp(NeonPalette.MOON, 0.55)
	m.set_shader_parameter(&"foam", foam.darkened(0.25))
	m.set_shader_parameter(&"churn", NeonPalette.WATER.lerp(foam, 0.4))
	return m


func _process(delta: float) -> void:
	_clock += delta
	step(delta, WaterQuery.bodies.entries(), _clock)
	_draw_bands()


## Adds stern points of moving hulls among [param entries] and drops old points.
func step(delta: float, entries: Array, now: float) -> void:
	heads.clear()
	for e: WaterOccupants.Entry in entries:
		var hull := WaveHull.of(e.body)
		if hull == Vector3.ZERO or e.under:
			continue
		var id := e.body.get_instance_id()
		var v := Vector2(e.velocity.x, e.velocity.z).length()
		_since[id] = float(_since.get(id, 0.0)) + delta
		_spray[id] = float(_spray.get(id, 0.0)) - delta
		if v < FROM_SPEED:
			continue
		var back := -WaveHull.facing(e.body, Vector2(0, 1))
		var middle := WaveHull.drawn_at(e)
		var at := middle + back * hull.x * TRANSOM
		var full := hull.y * BEAM
		_full[id] = full
		var head := Vector4(at.x, at.y, full * lerpf(SLOW_WIDTH, 1.0, power(v)), now)
		heads[id] = head
		var band: Array = trails.get(id, [])
		var way := INF if band.is_empty() else _way(band[-1], head)
		if way != INF and way > JUMP + 2.0 * v * maxf(float(_since[id]), delta):
			band.clear()
		if way < SPACING and float(_since[id]) < EVERY:
			continue
		_since[id] = 0.0
		band.append(head)
		trails[id] = band
		_spray_at(id, e, v, middle + back * hull.x * 0.5)
	_age(now)


static func _way(a: Vector4, b: Vector4) -> float:
	return Vector2(a.x, a.y).distance_to(Vector2(b.x, b.y))


func _age(now: float) -> void:
	for id: int in trails.keys():
		var band: Array = trails[id]
		while not band.is_empty() and now - (band[0] as Vector4).w > LIFE:
			band.pop_front()
		if band.is_empty():
			trails.erase(id)


## Strength 0..1 of the churn at [param v] m/s.
static func power(v: float) -> float:
	return smoothstep(POWER.x, POWER.y, v)


## Half width of a point of [param band] at age [param age] s: widens over its life.
static func width(half: float, age: float) -> float:
	return half * lerpf(1.0, WIDEN, clampf(age / LIFE, 0.0, 1.0))


## The points of body [param id] up to its stern now, oldest first; always one just FRONT m
## behind the stern, where the band has all its foam.
func path(id: int) -> Array[Vector4]:
	var out: Array[Vector4] = []
	out.assign(trails.get(id, []))
	if not heads.has(id) or out.is_empty():
		return out
	var head: Vector4 = heads[id]
	while out.size() > 1 and _way(out[-1], head) < FRONT:
		out.pop_back()
	var way := _way(out[-1], head)
	if way > FRONT + 0.01:
		out.append(head.lerp(out[-1], FRONT / way))
	if way > 0.01:
		out.append(head)
	return out


## The band along [param points] as drawn at time [param now]: (x, z, half width, foam), foam
## 0..1 by the way behind the stern: none at the very end, all from FRONT m on, then looser.
static func band_of(points: Array[Vector4], now: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var behind := 0.0
	for i: int in range(points.size() - 1, -1, -1):
		var p := points[i]
		if i < points.size() - 1:
			behind += _way(p, points[i + 1])
		var front := smoothstep(0.0, FRONT, behind)
		var half := width(p.z, now - p.w) * lerpf(FRONT_WIDTH, 1.0, front)
		var loose := lerpf(1.0, LOOSE.z, smoothstep(LOOSE.x, LOOSE.y, behind))
		out.append(Vector4(p.x, p.y, half, front * loose))
	out.reverse()
	return out


func _spray_at(id: int, e: WaterOccupants.Entry, v: float, at: Vector2) -> void:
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
		_strip(path(id), y, float(_full.get(id, 1.0)))


func _strip(points: Array[Vector4], y: float, full: float) -> void:
	var band := band_of(points, _clock)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in band.size():
		var p := band[i]
		var q := band[mini(i + 1, band.size() - 1)]
		var o := band[maxi(i - 1, 0)]
		var along := Vector2(q.x - o.x, q.y - o.y).normalized()
		var life := 1.0 - clampf((_clock - points[i].w) / LIFE, 0.0, 1.0)
		var side := Vector2(-along.y, along.x) * p.z
		var strong := clampf(inverse_lerp(SLOW_WIDTH, 1.0, points[i].z / full), 0.0, 1.0)
		for k: float in [-1.0, 1.0]:
			_mesh.surface_set_color(Color(k * 0.5 + 0.5, life, p.w, strong))
			_mesh.surface_add_vertex(Vector3(p.x + side.x * k, y + LIFT, p.y + side.y * k))
	_mesh.surface_end()


## Water level under the body with trail [param id] (its last report), for the band height.
func _level_of(id: int) -> float:
	for e: WaterOccupants.Entry in WaterQuery.bodies.entries():
		if e.body != null and e.body.get_instance_id() == id:
			_levels[id] = e.level
	return float(_levels.get(id, 0.0))
