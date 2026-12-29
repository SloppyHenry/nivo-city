class_name BuildJuice
extends Node3D
## Tactile city-builder feedback: expanding Neon ground pulse rings + place/demolish
## sounds with slight pitch variation.

const DURATION := 0.24
## The ring around something the AI built stays longer and is silent ([method glow]).
const GLOW_DURATION := 0.9

var _pulses: Array[Dictionary] = []
var _place_sound: AudioStream
var _demolish_sound: AudioStream
var _player := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "BuildJuice"
	_rng.randomize()
	_place_sound = load(SoundPaths.BUILD_PLACE) as AudioStream
	_demolish_sound = load(SoundPaths.BUILD_DEMOLISH) as AudioStream
	_player.volume_db = SoundPaths.BUILD_DB
	_player.bus = &"SFX"
	add_child(_player)


## Triggers a Neon ring pulse and crisp sound at world xz [pos].
func pulse(
	pos: Vector2, color: Color = NeonPalette.NEON_CYAN, radius: float = 7.0, demolish: bool = false
) -> void:
	_ring(Vector3(pos.x, 0.55, pos.y), color, radius, DURATION)
	if _player != null and is_inside_tree():
		_player.stream = _demolish_sound if demolish else _place_sound
		_player.pitch_scale = _rng.randf_range(0.94, 1.08)
		_player.play()


## A slow ring without a sound at [param pos].
func glow(pos: Vector3, radius: float, color: Color = NeonPalette.NEON_CYAN) -> void:
	_ring(pos, color, radius, GLOW_DURATION)


func _ring(pos: Vector3, color: Color, radius: float, time: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh(1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mi.material_override = mat
	mi.position = pos
	mi.scale = Vector3(0.4, 1.0, 0.4)
	add_child(mi)
	var target := maxf(2.0, radius)
	_pulses.append(
		{"node": mi, "mat": mat, "color": color, "target": target, "t": 0.0, "time": time}
	)


func _process(delta: float) -> void:
	var i := _pulses.size() - 1
	while i >= 0:
		var p: Dictionary = _pulses[i]
		p["t"] = float(p["t"]) + delta
		var u := clampf(float(p["t"]) / float(p["time"]), 0.0, 1.0)
		var mi := p["node"] as MeshInstance3D
		if u >= 1.0:
			mi.queue_free()
			_pulses.remove_at(i)
		else:
			var ease_out := 1.0 - pow(1.0 - u, 3.0)
			var s := lerpf(0.4, float(p["target"]), ease_out)
			mi.scale = Vector3(s, 1.0, s)
			var c: Color = p["color"]
			(p["mat"] as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b, (1.0 - u) * 0.85)
		i -= 1


static func _ring_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner := r * 0.82
	var segs := 28
	for i: int in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * inner, 0.0, sin(a0) * inner)
		var p1 := Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p2 := Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var p3 := Vector3(cos(a1) * inner, 0.0, sin(a1) * inner)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p3)
	return st.commit()
