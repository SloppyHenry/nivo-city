extends RefCounted
## The step of wave_step.gdshader on the CPU, same formula, for small fields in tests:
## damped wave equation, dry cells hold 0, a dry neighbour takes the own height (mirror edge),
## drops push down with a Gauss bell, waves fade out towards the field edge.

const EDGE_FADE := 0.06

var n := 32
var h := PackedFloat32Array()
var prev := PackedFloat32Array()
## true = water.
var wet := PackedByteArray()
var speed := 0.45
var damping := 0.985


func _init(size := 32) -> void:
	n = size
	h.resize(n * n)
	prev.resize(n * n)
	wet.resize(n * n)
	wet.fill(1)


func at(x: int, y: int) -> float:
	return h[y * n + x]


func _side(x: int, y: int, own: float) -> float:
	if x < 0 or y < 0 or x >= n or y >= n:
		return 0.0
	return h[y * n + x] if wet[y * n + x] == 1 else own


## One step; [param drops] Vector4(x, y in cells, radius in cells, strength).
func step(drops: Array[Vector4] = []) -> void:
	var next := PackedFloat32Array()
	next.resize(n * n)
	for y: int in n:
		for x: int in n:
			var i := y * n + x
			if wet[i] == 0:
				continue
			var c := h[i]
			var sum := (
				_side(x + 1, y, c) + _side(x - 1, y, c) + _side(x, y + 1, c) + _side(x, y - 1, c)
			)
			var v := (2.0 * c - prev[i] + speed * (sum - 4.0 * c)) * damping
			for d: Vector4 in drops:
				var off := (Vector2(x + 0.5, y + 0.5) - Vector2(d.x, d.y)) / d.z
				v -= d.w * exp(-off.dot(off) * 2.0)
			var uv := Vector2(x + 0.5, y + 0.5) / n
			var e := minf(minf(uv.x, uv.y), minf(1.0 - uv.x, 1.0 - uv.y))
			next[i] = v * smoothstep(0.0, EDGE_FADE, e)
	prev = h
	h = next
