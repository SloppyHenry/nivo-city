extends "res://tests/test_case.gd"
## The wind's waves ([WaterChop]) at walls, on the CPU twin of the wave step: they run back
## from a wall, leave the water behind it calmer and never build up in a narrow basin.

const REF := preload("res://tests/helpers/wave_reference.gd")
const N := 64
## A plain wave along +x: length in cells, height, speed of the field (cells per step).
const LONG := 24.0
const HIGH := 0.05

var _t := 0


func _wave(x: int, _y: int) -> float:
	return HIGH * sin(TAU / LONG * (x - sqrt(0.45) * _t))


func _field() -> RefCounted:
	var r: RefCounted = REF.new(N)
	r.set("wind", _wave)
	_t = 0
	return r


func _wall(r: RefCounted, x0: int, x1: int, y0: int, y1: int) -> void:
	var wet: PackedByteArray = r.get("wet")
	for y: int in range(y0, y1):
		for x: int in range(x0, x1):
			wet[y * N + x] = 0
	r.set("wet", wet)


## Largest height of field and wind together (x = total, y = field alone) at a cell.
func _top(r: RefCounted, x: int, y: int, steps: int) -> Vector2:
	var out := Vector2.ZERO
	for i: int in steps:
		_t += 1
		r.call("step")
		var h: float = r.call("at", x, y)
		out = Vector2(maxf(out.x, absf(h + _wave(x, y))), maxf(out.y, absf(h)))
	return out


func test_open_water_needs_no_field() -> void:
	assert_eq(_top(_field(), 30, 30, 60).y, 0.0, "ohne Kante bleibt das Feld ruhig")


func test_a_wall_throws_waves_back_and_shelters() -> void:
	var r := _field()
	_wall(r, 32, 35, 8, 56)
	_top(r, 30, 32, 120)
	var before := _top(r, 30, 32, 50).x
	var behind := _top(r, 37, 32, 50).x
	assert_true(before > HIGH * 1.3, "davor höher: %.3f" % before)
	assert_true(behind < HIGH * 0.75, "dahinter ruhiger: %.3f" % behind)


func test_a_narrow_basin_does_not_build_up() -> void:
	for width: int in [12, 18, 24, 36]:
		var r := _field()
		_wall(r, 0, 10, 0, N)
		_wall(r, 10 + width, N, 0, N)
		var early := _top(r, 12, 32, 150).x
		var late := _top(r, 12, 32, 350).x
		assert_true(late < HIGH * 6.0, "Breite %d: %.3f" % [width, late])
		assert_true(late < early * 1.5, "Breite %d wächst nicht: %.3f, %.3f" % [width, early, late])


## A number as the shader writes it: 7.3, 1.0.
func _num(v: float) -> String:
	var s := String.num(v, 2)
	return s if s.contains(".") else s + ".0"


func test_shader_and_script_share_their_numbers() -> void:
	var code := FileAccess.get_file_as_string(
		"res://src/world/terrain/water/waves/water_chop.gdshaderinc"
	)
	for w: Vector3 in WaterChop.WAVES:
		assert_true(
			code.contains("vec3(%s, %s, %s)" % [_num(w.x), _num(w.y), _num(w.z)]), "Welle %s" % w
		)
	assert_true(
		code.contains(
			"mix(%s, %s," % [String.num(WaterChop.CALM, 3), String.num(WaterChop.STORM, 3)]
		),
		"Höhe"
	)
	assert_true(code.contains("CHOP_SWELL_SPEED = %s;" % _num(WaterChop.SWELL_SPEED)), "Tempo")
