class_name StreetLight
extends RefCounted
## Light of lamps, signs, shop windows and entrances on ground, walls and vehicles: hands the
## places of all lights to the shaders (`street_light.gdshaderinc`), which add the light in the
## color and relief of every surface. Rust sorts them into a grid (`StreetLightNative`).

const NATIVE := &"StreetLightNative"
const OVERLAY: Shader = preload("res://assets/shaders/street_light_overlay.gdshader")
## Nodes with the additive patches of light the shaders replace.
const PATCHES := &"light_patches"
## Pass of a material that adds the light ([SnowLayer] puts it back when the snow is gone).
const PASS := &"light_pass"
const GROUND := 6.0
const BODY := 0.7

## Off: the additive patches lie on the ground instead ([method follow_settings]).
static var enabled := false

static var _lamps := PackedVector3Array()
static var _lamp_colors := PackedColorArray()
static var _doors := PackedVector3Array()
static var _panes: Array[Transform3D] = []
static var _sills := PackedFloat32Array()
## Lights of the signs per owner: transforms and colors.
static var _signs: Dictionary[int, Dictionary] = {}
## The grid belongs to the texture as long as the shaders read it.
static var _texture: ImageTexture = null
static var _asked := false
## Plain materials with a pass of their own; it hangs on them only while the light is on.
static var _plain: Array[WeakRef] = []
static var _tidy_at := 256
static var _lock := Mutex.new()


static func set_lamps(places: Array[Transform3D], colors: Array[Color]) -> void:
	_lamps.clear()
	for place: Transform3D in places:
		_lamps.append(place.origin)
	_lamp_colors = PackedColorArray(colors)
	_renew()


## Entrances and shop windows of [param houses]; [param panes] as `CityNeonNative.plan` lists them.
static func set_houses(houses: Array[GlbPlacement], panes: Dictionary) -> void:
	_doors.clear()
	for p: GlbPlacement in houses:
		var at := EntranceLamps.of(p.group + "/" + p.model)
		for lamp: Vector2 in [Vector2(at.r, at.g), Vector2(at.b, at.a)]:
			if lamp != Vector2.ZERO:
				_doors.append(p.transform * Vector3(lamp.x, 0.0, lamp.y))
	_panes.assign(panes["transforms"])
	_sills = panes["sills"]
	_renew()


## The light patches [param pools] of the signs of [param owner] and their [param colors]; they
## start at the wall. Forgotten with the owner.
static func set_signs(owner: Node, pools: Array, colors: Array[Color]) -> void:
	var id := owner.get_instance_id()
	var feet: Array[Transform3D] = []
	for pool: Transform3D in pools:
		var out := pool.basis.z.normalized()
		var back := pool.basis.z * 0.5 - out * CityNeon.POOL_WALL
		feet.append(pool.translated(-back + Vector3.DOWN * CityNeon.POOL_Y))
	_signs[id] = {"feet": feet, "colors": PackedColorArray(colors)}
	owner.tree_exiting.connect(_forget.bind(id), CONNECT_ONE_SHOT)
	_renew()


## The colors of [param palette] at [param indices].
static func pick(indices: PackedInt32Array, palette: Array[Color]) -> Array[Color]:
	var out: Array[Color] = []
	for i: int in indices:
		out.append(palette[i])
	return out


static func _forget(id: int) -> void:
	_signs.erase(id)
	_renew()


## Lets a plain material [param mat] take the light in its [param color], [param strength] as in
## the shaders: the dark ground takes more than a figure.
static func put_on(mat: BaseMaterial3D, color: Color, strength := GROUND) -> void:
	var light := ShaderMaterial.new()
	light.shader = OVERLAY
	light.set_shader_parameter(&"color", color)
	light.set_shader_parameter(&"strength", strength)
	mat.set_meta(PASS, light)
	mat.next_pass = pass_of(mat)
	_lock.lock()
	_plain.append(weakref(mat))
	if _plain.size() > _tidy_at:
		_plain = _plain.filter(func(ref: WeakRef) -> bool: return ref.get_ref() != null)
		_tidy_at = maxi(256, _plain.size() * 2)
	_lock.unlock()


## The pass that lights [param mat], null while this light and [CarLight] are off: an empty pass
## would still draw every street a second time.
static func pass_of(mat: Material) -> Material:
	var lit := enabled or CarLight.enabled
	return mat.get_meta(PASS) if lit and mat.has_meta(PASS) else null


## Hangs the passes on the plain materials or takes them off; snow stays where it lies.
static func hang() -> void:
	_lock.lock()
	for ref: WeakRef in _plain:
		var mat := ref.get_ref() as Material
		if mat != null:
			_hang(mat)
	_lock.unlock()


## Puts the light of [param mat] below the pass it has, or takes it out.
static func _hang(mat: Material) -> void:
	var own: Material = mat.get_meta(PASS)
	var above := own.next_pass if mat.next_pass == own else mat.next_pass
	own.next_pass = above if pass_of(mat) != null else null
	mat.next_pass = own if pass_of(mat) != null else above


## On unless the option `light_quality` asks for the cheap patches; changes with it.
static func follow_settings() -> void:
	if not Settings.changed.is_connected(_on_settings):
		Settings.changed.connect(_on_settings)
	_on_settings(&"graphics")


static func wanted(quality: SettingsOptions.Quality) -> bool:
	return quality != SettingsOptions.Quality.LOW


static func _on_settings(section: StringName) -> void:
	var on := wanted(Settings.data.graphics.light_quality)
	if section == &"graphics" and on != enabled:
		use(on, Engine.get_main_loop() as SceneTree)


## Shows either the light in the shaders or the patches.
static func use(on: bool, tree: SceneTree) -> void:
	enabled = on
	tree.set_group(PATCHES, &"visible", not on)
	hang()
	_show()


## [param node] draws patches of light the shaders replace.
static func replaces(node: Node3D) -> void:
	node.add_to_group(PATCHES)
	node.visible = not enabled


## Once per frame at most: many shops change together.
static func _renew() -> void:
	if not _asked:
		_asked = true
		_show.call_deferred()


static func _show() -> void:
	_asked = false
	if not enabled or not ClassDB.class_exists(NATIVE):
		RenderingServer.global_shader_parameter_set(&"street_light_grid", Vector4.ZERO)
		return
	var feet: Array[Transform3D] = []
	var colors := PackedColorArray()
	for s: Dictionary in _signs.values():
		feet.append_array(s["feet"])
		colors.append_array(s["colors"])
	var warm := NeonPalette.LAMP_WARM
	var g: Dictionary = ClassDB.class_call_static(
		NATIVE, &"grid", _lamps, _lamp_colors, feet, colors, _doors, _panes, _sills, warm
	)
	if g["height"] > 0:
		var image := Image.create_from_data(
			g["width"], g["height"], false, Image.FORMAT_RGBAF, g["data"]
		)
		_texture = ImageTexture.create_from_image(image)
		RenderingServer.global_shader_parameter_set(&"street_lights", _texture.get_rid())
	RenderingServer.global_shader_parameter_set(&"street_light_grid", g["grid"])
