class_name BuildJuice
extends Node3D
## Tactile city-builder feedback: expanding Neon ground pulse rings + crisp procedural
## place/demolish synth sounds with slight pitch variation.

const DURATION := 0.24
const SAMPLE_RATE := 22050

var _pulses: Array[Dictionary] = []
var _place_wav: AudioStreamWAV
var _demolish_wav: AudioStreamWAV
var _player := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	name = "BuildJuice"
	_rng.randomize()
	_place_wav = _synth_tone(520.0, 880.0, 0.065)
	_demolish_wav = _synth_tone(240.0, 95.0, 0.095)
	_player.volume_db = -10.0
	add_child(_player)


## Triggers a Neon ring pulse and crisp sound at world xz [pos].
func pulse(
	pos: Vector2, color: Color = NeonPalette.NEON_CYAN, radius: float = 7.0, demolish: bool = false
) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh(1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = color
	mi.material_override = mat
	mi.position = Vector3(pos.x, 0.55, pos.y)
	mi.scale = Vector3(0.4, 1.0, 0.4)
	add_child(mi)
	_pulses.append({"node": mi, "mat": mat, "color": color, "target": maxf(2.0, radius), "t": 0.0})
	if _player != null and is_inside_tree():
		_player.stream = _demolish_wav if demolish else _place_wav
		_player.pitch_scale = _rng.randf_range(0.94, 1.08)
		_player.play()


func _process(delta: float) -> void:
	var i := _pulses.size() - 1
	while i >= 0:
		var p: Dictionary = _pulses[i]
		p["t"] = float(p["t"]) + delta
		var u := clampf(float(p["t"]) / DURATION, 0.0, 1.0)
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


static func _synth_tone(f0: float, f1: float, dur: float) -> AudioStreamWAV:
	var n := int(dur * float(SAMPLE_RATE))
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i: int in n:
		var u := float(i) / float(n)
		var freq := lerpf(f0, f1, u)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := (1.0 - u) * (1.0 - u)
		var sample := clampi(int(sin(phase) * env * 14000.0), -32767, 32767)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.data = data
	return wav
