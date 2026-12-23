class_name LawnMesh
extends RefCounted
## One patch of grass for [GrassField]: flat, angular blades spread evenly over a disc, 1 m high
## (the instance sets the height). Patches overlap, so together they close to a lawn.
## UV.y runs from the root (1) to the tip (0), as in the grass textures.

const SEED := 4711
const BLADES := 48
## Radius of a patch (m), width of a blade at the root (m), lean of the tip (m).
const REACH := 0.52
const WIDTH := 0.05
const LEAN := 0.09
## Height and width of the upper half of a blade, as shares.
const KNEE := 0.55
const TAPER := 0.6
const GOLDEN := 2.39996


static func build() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in BLADES:
		# Sunflower pattern: even cover without a grid showing.
		var r := REACH * sqrt((i + 0.5) / BLADES)
		var turn := i * GOLDEN
		var foot := Vector3(cos(turn) * r, 0.0, sin(turn) * r)
		_blade(st, foot, rng)
	st.index()
	return st.commit()


static func _blade(st: SurfaceTool, foot: Vector3, rng: RandomNumberGenerator) -> void:
	var yaw := rng.randf() * TAU
	var side := Vector3(cos(yaw), 0.0, sin(yaw)) * WIDTH * rng.randf_range(0.8, 1.3) * 0.5
	var lean := Vector3(-side.z, 0.0, side.x).normalized() * LEAN * rng.randf_range(0.3, 1.0)
	var tall := rng.randf_range(0.65, 1.0)
	var knee := foot + lean * 0.3 + Vector3.UP * tall * KNEE
	var tip := foot + lean + Vector3.UP * tall
	_quad(st, [foot - side, foot + side, knee + side, knee - side], 1.0, 1.0 - KNEE)
	var thin := side * TAPER
	_quad(st, [knee - thin, knee + thin, tip + thin, tip - thin], 1.0 - KNEE, 0.02)


static func _quad(st: SurfaceTool, p: Array[Vector3], low: float, high: float) -> void:
	for k: int in [0, 2, 1, 0, 3, 2]:
		# Light from above as on the ground, so blades seen from behind are not black.
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.5, low if k < 2 else high))
		st.add_vertex(p[k])
