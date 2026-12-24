class_name ArenaAudience
extends Node3D
## The audience of an [ArenaHall]: full figures close to the camera, simple instanced ones
## ([AudienceFigure]) beyond. Who is there and where is worked out by the native library.

const TICK_S := 0.4
## People at most and full figures at most, by light quality ([enum SettingsOptions.Quality]).
const MOST: Array[int] = [500, 1000, 1500, 1800]
## A full figure costs as much as all simple ones together (about 0.15 ms of the processor).
const FIGURES: Array[int] = [3, 5, 8, 10]
## Seconds of the clock after which the shader starts over; its waves fit in about whole.
const LOOP_S := 600.0

var hall: ArenaHall
var rules: RefCounted
## Seconds of the server clock and hours ([method Arena.hours]).
var seconds := 0.0
var hours := 0.0
var _crowd := MultiMeshInstance3D.new()
var _material := AudienceFigure.material()
var _figures: Dictionary[int, NightFigure] = {}
var _waiting: Array[Dictionary] = []
var _until := 0.0


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = AudienceFigure.mesh()
	_crowd.name = "Menge"
	_crowd.multimesh = mm
	_crowd.material_override = _material
	_crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crowd)


## Clothes of the looks, as the full figures wear them.
static func colors() -> PackedColorArray:
	var out := PackedColorArray()
	for i: int in ClassDB.class_get_integer_constant(ArenaShow.NATIVE, &"LOOKS"):
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		out.append(CitizenProfileGenerator.generate(rng).top_color.srgb_to_linear())
	return out


## People shown: simple and full figures.
func counts() -> Vector2i:
	return Vector2i(_crowd.multimesh.instance_count, _figures.size())


## Call every frame with the camera at [param eye] (in the hall) and the energy of the show.
func advance(delta: float, eye: Vector3, energy: float) -> void:
	_material.set_shader_parameter(&"beat_s", fmod(seconds, LOOP_S))
	_material.set_shader_parameter(&"energy", energy)
	_until -= delta
	if _until <= 0.0:
		_until = TICK_S
		_refresh(eye)
	# One body per frame: building one takes a moment.
	if not _waiting.is_empty():
		_build(_waiting.pop_front())


func clear() -> void:
	_until = 0.0
	_waiting.clear()
	for place: int in _figures.keys():
		_dismiss(place)


func _refresh(eye: Vector3) -> void:
	rules.call(&"keep_free", hall.taken.call())
	var quality := clampi(Settings.data.graphics.light_quality, 0, MOST.size() - 1)
	if rules.call(&"tick", hours, seconds, eye, MOST[quality], FIGURES[quality]):
		_show_crowd(rules.call(&"far"))
	_material.set_shader_parameter(&"cheer", rules.call(&"cheer"))
	var keep := {}
	_waiting.clear()
	for f: Dictionary in rules.call(&"figures"):
		var place: int = f["platz"]
		keep[place] = true
		if _figures.has(place) and _figures[place].person == int(f["person"]):
			_figures[place].play(f["clip"], seconds + float(f["vor"]))
		else:
			_waiting.append(f)
	for place: int in _figures.keys():
		if not keep.has(place):
			_dismiss(place)


func _show_crowd(buffer: PackedFloat32Array) -> void:
	var per := ClassDB.class_get_integer_constant(ArenaShow.NATIVE, &"PER_FAR")
	_crowd.multimesh.instance_count = buffer.size() / per
	if not buffer.is_empty():
		_crowd.multimesh.buffer = buffer


func _build(f: Dictionary) -> void:
	var place: int = f["platz"]
	if _figures.has(place):
		_dismiss(place)
	var figure := NightFigure.new()
	add_child(figure)
	figure.setup(f["person"])
	figure.position = f["pos"]
	figure.rotation.y = float(f["rot"]) + PI
	figure.play(f["clip"], seconds + float(f["vor"]))
	_figures[place] = figure


func _dismiss(place: int) -> void:
	_figures[place].leave()
	_figures.erase(place)
