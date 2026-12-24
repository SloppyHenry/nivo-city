class_name MetroTraffic
extends MultiMeshInstance3D
## Trains of the edited lines in the view below the ground: plain cars in the color of their
## line, on the timetable of the game (`MetroMapNative`).

## Outline of a car and its floor above the rail top (m).
const CAR := Vector3(2.7, 2.7, 14.4)
const FLOOR := 0.6
## Numbers per car in `MetroMapNative.cars`.
const ROW := 5
const GLOW := 0.45

## One timetable per line and its color.
var _lines: Array[RefCounted] = []
var _colors: Array[Color] = []
var _counts: Array[int] = []


func _init() -> void:
	name = "Zuege"
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _car()


## Takes over the subway [param metro] of the map.
func use(metro: Dictionary) -> void:
	_lines.clear()
	_colors.clear()
	_counts.clear()
	var json := JSON.stringify(metro, "", true, true)
	for l: Dictionary in metro.get("linien", []):
		var native: RefCounted = ClassDB.instantiate(MapMetro.NATIVE)
		if not (native.call(&"read", json) as PackedStringArray).is_empty():
			continue
		if native.call(&"start", int(l["id"])):
			_lines.append(native)
			_colors.append(MetroSession.color(l))
			_counts.append(int(native.call(&"train_count")))


func count() -> int:
	var out := 0
	for n: int in _counts:
		out += n
	return out


func _process(_delta: float) -> void:
	if visible:
		show_at(float(Time.get_ticks_msec()) / 1000.0)


## Places all cars as they stand at second [param now].
func show_at(now: float) -> void:
	var paint: Array[Color] = []
	var at := cars(now, paint)
	if multimesh.instance_count != at.size():
		multimesh.instance_count = at.size()
	for i: int in at.size():
		multimesh.set_instance_transform(i, at[i])
		multimesh.set_instance_color(i, paint[i])


## Poses of all cars at second [param now], their colors go into [param paint].
func cars(now: float, paint: Array[Color]) -> Array[Transform3D]:
	var at: Array[Transform3D] = []
	for i: int in _lines.size():
		for train: int in _counts[i]:
			var v: PackedFloat64Array = _lines[i].call(&"cars", train, now)
			for j: int in range(0, v.size(), ROW):
				var turn := Basis.from_euler(Vector3(v[j + 4], v[j + 3], 0.0))
				var middle := Vector3(v[j], v[j + 1] + FLOOR + CAR.y * 0.5, v[j + 2])
				at.append(Transform3D(turn, middle))
				paint.append(_colors[i])
	return at


static func _car() -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = CAR
	var arr := box.get_mesh_arrays()
	var glow := PackedVector2Array()
	glow.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	glow.fill(Vector2(GLOW, 0.0))
	arr[Mesh.ARRAY_TEX_UV] = glow
	arr[Mesh.ARRAY_TANGENT] = null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out
