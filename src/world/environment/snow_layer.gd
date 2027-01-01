class_name SnowLayer
extends RefCounted
## The snow on ground materials without snow of their own: a second pass over the same meshes
## ([member Material.next_pass]). Without a snow cover it would draw every street and every
## terrain tile a second time and show nothing, so it hangs on the materials only while snow
## lies ([method show_cover], from [WeatherView]).

const SHADER: Shader = preload("res://assets/shaders/snow_overlay.gdshader")
## The shader shows nothing up to this cover.
const NONE := 0.001

static var _pass: ShaderMaterial
static var _lies := false
static var _grounds: Array[WeakRef] = []
static var _lock := Mutex.new()


## Snow will lie on everything drawn with [param mat].
static func put_on(mat: Material) -> void:
	_lock.lock()
	_grounds.append(weakref(mat))
	lay(mat)
	_lock.unlock()


## Snow cover of the weather (0..1).
static func show_cover(cover: float) -> void:
	if (cover > NONE) == _lies:
		return
	_lock.lock()
	_lies = cover > NONE
	var kept: Array[WeakRef] = []
	for ref: WeakRef in _grounds:
		var mat := ref.get_ref() as Material
		if mat != null:
			lay(mat)
			kept.append(ref)
	_grounds = kept
	_lock.unlock()


## The passes of [param mat]: the light of the streets, the snow on top. Even the last rest of snow
## hangs here, which must not take the light away.
static func lay(mat: Material) -> void:
	var snow := _layer() if _lies else null
	var light := StreetLight.pass_of(mat)
	if light != null:
		light.next_pass = snow
	mat.next_pass = light if light != null else snow


static func _layer() -> ShaderMaterial:
	if _pass == null:
		_pass = ShaderMaterial.new()
		_pass.shader = SHADER
	return _pass
