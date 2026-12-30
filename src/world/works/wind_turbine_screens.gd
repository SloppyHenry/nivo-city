class_name WindTurbineScreens
extends RefCounted
## Screens, instruments and signs of a [WindTurbine]: the screens show its rotor, the wind and
## the power as they are now, the hands and lamps on the cabinets move along.

const SCREEN: Shader = preload("res://src/world/works/wind_screen.gdshader")
const CABINET: Shader = preload("res://src/world/works/wind_cabinet.gdshader")
const PICTURE := "res://assets/textures/bilder/%s.webp"
const EAST := PI / 2.0
const BACK := PI
## [place, turn, size, in the nacelle].
const PLACES: Array[Array] = [
	[Vector3(-1.18, 1.7, 0.06), EAST, Vector2(0.46, 0.32), false],
	[Vector3(-1.565, 80.0, 4.6), EAST, Vector2(0.96, 0.56), true],
]
## Instruments: [picture, kind for the shader of [LivePicture], place, turn, size, in the nacelle].
const PANELS: Array[Array] = [
	["kw_anzeige_1", 1, Vector3(-1.2, 1.38, -0.62), EAST, Vector2(0.44, 0.22), false],
	["kw_anzeige_2", 2, Vector3(-0.23, 79.95, 5.9), BACK, Vector2(0.5, 0.25), true],
]
## Front of the control cabinet in the nacelle: place, turn, size.
const FRONT := "wr_schrank_front"
const FRONT_AT := Vector3(-0.95, 79.32, 5.88)
const FRONT_SIZE := Vector2(0.64, 1.28)
## Ends of its scales (m/s, MW, turns a minute), and from which wind on it stands still.
const SCALES := Vector3(30.0, 2.5, 15.0)
const STORM := 0.92
## Signs: [picture, place, turn, size, in the nacelle].
const SIGNS: Array[Array] = [
	["kw_schild_hochspannung", Vector3(-1.2, 1.1, 0.06), EAST, Vector2(0.26, 0.26), false],
	["kw_schild_hochspannung", Vector3(-0.23, 79.5, 5.9), BACK, Vector2(0.34, 0.34), true],
	["kw_schild_helm", Vector3(-1.02, 1.75, -1.83), -2.633, Vector2(0.4, 0.4), false],
	["wr_schild_gurt", Vector3(1.73, 1.7, 0.99), -2.09, Vector2(0.36, 0.36), false],
	["wr_schautafel_wind", Vector3(-1.45, 1.7, 1.28), 2.29, Vector2(0.84, 0.56), false],
	["wr_blatt_schaltplan", Vector3(1.6, 80.0, 4.1), -EAST, Vector2(0.88, 0.74), true],
]
const SEEN_M := 9.0
const SIGN_M := 40.0
const FONT_PX := 44
## Share of the screen height one line of numbers takes.
const LINE := 0.13

var _screens: Array[MeshInstance3D] = []
var _numbers: Array[Label3D] = []
var _live: Array[ShaderMaterial] = []
var _front := ShaderMaterial.new()


## Puts them up: on [param foot] what stands still, on [param top] what turns with the nacelle.
func _init(foot: Node3D, top: Node3D) -> void:
	for raw: Array in PLACES:
		var size: Vector2 = raw[2]
		var look := ShaderMaterial.new()
		look.shader = SCREEN
		look.set_shader_parameter(&"aspect", size.x / size.y)
		var mi := _quad(look, raw[0], raw[1], size, SEEN_M)
		_screens.append(mi)
		mi.add_child(_label(size))
		(top if bool(raw[3]) else foot).add_child(mi)
	for raw: Array in PANELS:
		var picture := load(PICTURE % str(raw[0])) as Texture2D
		var look := ShaderMaterial.new()
		look.shader = LivePicture.SHADER
		look.set_shader_parameter(&"picture", picture)
		look.set_shader_parameter(&"canvas", picture.get_size())
		look.set_shader_parameter(&"kind", raw[1])
		look.set_shader_parameter(&"energy", 0.5)
		_live.append(look)
		(top if bool(raw[5]) else foot).add_child(_quad(look, raw[2], raw[3], raw[4], SIGN_M))
	_front.shader = CABINET
	_front.set_shader_parameter(&"picture", load(PICTURE % FRONT))
	top.add_child(_quad(_front, FRONT_AT, BACK, FRONT_SIZE, SIGN_M))
	for raw: Array in SIGNS:
		var look := StandardMaterial3D.new()
		look.albedo_texture = load(PICTURE % str(raw[0])) as Texture2D
		look.roughness = 0.7
		(top if bool(raw[4]) else foot).add_child(_quad(look, raw[1], raw[2], raw[3], SIGN_M))


static func _quad(
	look: Material, at: Vector3, turn: float, size: Vector2, seen: float
) -> MeshInstance3D:
	var mesh := QuadMesh.new()
	mesh.size = size
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = look
	out.position = at
	out.rotation.y = turn
	out.visibility_range_end = seen
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


func _label(size: Vector2) -> Label3D:
	var out := Label3D.new()
	out.position = Vector3(size.x * 0.26, size.y * 0.13, 0.003)
	out.pixel_size = size.y * LINE / FONT_PX
	out.font_size = FONT_PX
	out.outline_size = 0
	out.modulate = NeonPalette.NEON_CYAN
	_numbers.append(out)
	return out


## Whether somebody at [param here] can read one of the screens.
func is_near(here: Vector3) -> bool:
	return _screens.any(
		func(s: MeshInstance3D) -> bool: return here.distance_to(s.global_position) < SEEN_M
	)


func write(text: String) -> void:
	for l: Label3D in _numbers:
		l.text = text


## [param state] as in [member WindTurbine.state]; [param power] and [param wind] from 0 to 1.
func show_state(state: PackedFloat64Array, power: float, wind: float) -> void:
	for s: MeshInstance3D in _screens:
		var look := s.material_override as ShaderMaterial
		look.set_shader_parameter(&"angle", fposmod(state[0], TAU))
		look.set_shader_parameter(&"wind", wind)
		look.set_shader_parameter(&"power", power)
		look.set_shader_parameter(&"feathered", clampf(state[3] / 90.0, 0.0, 1.0))
	for look: ShaderMaterial in _live:
		look.set_shader_parameter(&"power", power)


## The cabinet: [param values] as the display says them (m/s, MW, turns a minute), [param wind]
## from 0 to 1, [param levers] of the works, the brake, the blades and the nacelle.
func show_cabinet(values: PackedFloat64Array, wind: float, levers: PackedInt32Array) -> void:
	var shares := Vector3(values[0], values[1], values[2]) / SCALES
	_front.set_shader_parameter(&"values", shares)
	var runs := 1.0 if values[1] > 0.0 else 0.0
	var follows := 1.0 if levers[3] == 0 else 0.0
	var storm := 1.0 if wind > STORM else 0.0
	_front.set_shader_parameter(&"lamps", Vector4(runs, follows, levers[1], storm))
	_front.set_shader_parameter(&"knobs", Vector3(levers[0], levers[2], 1.0 - follows))
