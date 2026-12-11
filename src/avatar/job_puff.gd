class_name JobPuff
extends Node3D
## "Puff" transformation cloud: billowing voxel smoke + neon glitter that envelops the figure,
## fires [param on_peak] while hidden, then quickly dissipates.

const DURATION := 0.85
const PEAK_TIME := 0.24
const SMOKE_COUNT := 18
const GLITTER_COUNT := 22

var _time := 0.0
var _peaked := false
var _on_peak: Callable
var _smoke: Array[Dictionary] = []
var _glitter: Array[Dictionary] = []


## Spawns a puff cloud at [param pos] under [param parent]; calls [param on_peak] at max density.
static func spawn(parent: Node3D, pos: Vector3, on_peak: Callable = Callable()) -> JobPuff:
	var puff := JobPuff.new()
	puff.name = "JobPuff"
	puff.position = pos
	puff._on_peak = on_peak
	parent.add_child(puff)
	return puff


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var smoke_mesh := BoxMesh.new()
	smoke_mesh.size = Vector3.ONE
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.92, 0.9, 0.98)
	smoke_mat.roughness = 1.0
	for _i: int in SMOKE_COUNT:
		var m := MeshInstance3D.new()
		m.mesh = smoke_mesh
		m.material_override = smoke_mat
		var angle := rng.randf() * TAU
		var r := rng.randf_range(0.15, 0.55)
		var origin := Vector3(cos(angle) * r, rng.randf_range(0.25, 1.55), sin(angle) * r)
		var vel := Vector3(
			cos(angle) * rng.randf_range(0.4, 1.1),
			rng.randf_range(0.3, 0.9),
			sin(angle) * rng.randf_range(0.4, 1.1)
		)
		var max_s := rng.randf_range(0.32, 0.58)
		m.position = origin
		m.scale = Vector3.ONE * 0.05
		add_child(m)
		_smoke.append({"node": m, "origin": origin, "vel": vel, "max": max_s})
	var glitter_mesh := BoxMesh.new()
	glitter_mesh.size = Vector3.ONE * 0.07
	var colors := [NeonPalette.NEON_CYAN, NeonPalette.NEON_PINK, NeonPalette.NEON_YELLOW]
	for i: int in GLITTER_COUNT:
		var m := MeshInstance3D.new()
		m.mesh = glitter_mesh
		var mat := StandardMaterial3D.new()
		var c: Color = colors[i % colors.size()]
		mat.albedo_color = c
		mat.emission_enabled = true
		mat.emission = c
		mat.emission_energy_multiplier = 2.4
		m.material_override = mat
		var angle := rng.randf() * TAU
		var r := rng.randf_range(0.2, 0.75)
		var origin := Vector3(cos(angle) * r, rng.randf_range(0.3, 1.65), sin(angle) * r)
		var vel := Vector3(
			cos(angle) * rng.randf_range(0.8, 1.9),
			rng.randf_range(0.5, 1.6),
			sin(angle) * rng.randf_range(0.8, 1.9)
		)
		m.position = origin
		add_child(m)
		_glitter.append({"node": m, "origin": origin, "vel": vel, "phase": rng.randf() * TAU})


func _process(delta: float) -> void:
	_time += delta
	if not _peaked and _time >= PEAK_TIME:
		_peaked = true
		if _on_peak.is_valid():
			_on_peak.call()
	if _time >= DURATION:
		queue_free()
		return
	var grow := clampf(_time / PEAK_TIME, 0.0, 1.0)
	var fade := clampf((_time - PEAK_TIME) / (DURATION - PEAK_TIME), 0.0, 1.0)
	var s_factor := ease(grow, 0.35) if _time < PEAK_TIME else (1.0 - ease(fade, 1.8))
	for item: Dictionary in _smoke:
		var node: MeshInstance3D = item["node"]
		node.position = (item["origin"] as Vector3) + (item["vel"] as Vector3) * _time
		node.scale = Vector3.ONE * maxf(0.001, float(item["max"]) * s_factor)
	for item: Dictionary in _glitter:
		var node: MeshInstance3D = item["node"]
		var phase: float = item["phase"]
		node.position = (item["origin"] as Vector3) + (item["vel"] as Vector3) * _time
		var twinkle := 0.55 + 0.45 * sin(_time * 24.0 + phase)
		var g_scale := (1.0 - fade) * twinkle
		node.scale = Vector3.ONE * maxf(0.001, g_scale)
		node.rotation.y = _time * 6.0 + phase
