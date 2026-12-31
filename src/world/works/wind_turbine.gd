class_name WindTurbine
extends Node3D
## The moving top of a wind turbine: nacelle, rotor, blades and shafts. It counts on what the
## server says ([WorksState]) with the same rules (`native/rust/src/works/wind.rs`) and the same
## weather, so all players see the same rotor. The nacelle is solid and takes a figure along.

const KEY := "arbeit/windkraftanlage"
const GROUP := &"windraeder"
## Middle of the rotor in the model.
const HUB := Vector3(0.0, 80.0, -5.6)
## Parts of the nacelle that show inside, only up to here (m); everything near, up to there.
const NEAR_M := 260.0
const INSIDE_M := 60.0
const FAR_M := 4000.0
const NACELLE: PackedStringArray = ["gondel", "gondel_schnee"]
const ROTOR: PackedStringArray = ["nabe", "welle", "scheibe"]
const FAR: PackedStringArray = ["gondel_weit", "rotor_weit"]
const HULL := "gondel_huelle"
const BLADE := "fluegel"
## The fast shaft turns so much quicker; more would only flicker.
const GEAR := 7.0
## A figure in this box of the nacelle rides along (below, above, half width, back, front).
const ABOARD := AABB(Vector3(-1.9, 78.0, -7.2), Vector3(3.8, 8.0, 14.2))
const LAMPS: Array[Vector3] = [
	Vector3(0.0, 81.0, 5.0),
	Vector3(0.0, 81.0, 1.6),
	Vector3(0.0, 81.0, -2.4),
	Vector3(0.0, 80.7, -5.6)
]
const LAMP_ENERGY := 0.45
## They would shine through the roof, so they are only on for somebody below it (m).
const ROOF := 81.8
const WARNING: Array[Vector3] = [Vector3(-1.2, 82.1, 6.62), Vector3(1.2, 82.1, 6.62)]
const WARNING_DOT := Color(1.0, 0.08, 0.05, 0.9)
const BLINK_S := 2.0
const FULL_MW := 2.0
const LOOK_EVERY := 0.5
## A difference to the server fades within this time (s).
const EASE_S := 1.5
const SNOW_FROM := 0.35
## Roof against rain and snow in the nacelle (m), and after which turn it is looked at anew.
const LID := Vector3(6.0, 0.1, 16.4)
const LID_AT := Vector3(0.0, 83.4, -0.1)
const LID_TURN := 0.06

## `func() -> Array` of wind (0 to 1), game second and snow cover; without one a light wind blows.
static var weather := Callable()
static var _all: Array[WindTurbine] = []

var site := ""
var state := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _facing := 0.0
var _news := -1
var _error := Vector2.ZERO
var _look := 0.0
var _wind := 0.3
var _seconds := 0.0
var _top := Node3D.new()
var _rotor := Node3D.new()
var _far_rotor: Node3D = null
var _fast: Node3D = null
var _snow: Node3D = null
var _blades: Array[Node3D] = []
var _screens: WindTurbineScreens = null
var _power := 0.0
var _read := false
var _lights: Array[OmniLight3D] = []
var _warning: Node3D = null
var _lid: MeshInstance3D = null
var _lid_yaw := 0.0
var _voice: AudioStreamPlayer3D = null


## Puts the tops on the towers among [param placed] below [param parent].
static func hang(parent: Node3D, placed: Array[GlbPlacement]) -> void:
	var scene: PackedScene = null
	for p: GlbPlacement in placed:
		if WorksState.key_of(p) != KEY:
			continue
		if scene == null:
			scene = load(BuildingAssets.path(KEY)) as PackedScene
		if scene == null:
			return
		var out := WindTurbine.new()
		out.transform = p.transform
		out.site = WorksState.id_of(KEY, p.transform.origin)
		var root := scene.instantiate() as Node3D
		out._build(root)
		root.free()
		parent.add_child(out)


## Endings of the nodes this class moves in the model [param key].
static func part_names(key: String) -> PackedStringArray:
	if key != KEY:
		return PackedStringArray()
	var out := PackedStringArray()
	for part: String in NACELLE + ROTOR + FAR + PackedStringArray([HULL, BLADE]):
		out.append("_" + part)
	return out


## Turn of the nacelle at the works [param site], 0 without one.
static func yaw_of(tree: SceneTree, of_site: String) -> float:
	for n: Node in tree.get_nodes_in_group(GROUP):
		if (n as WindTurbine).site == of_site:
			return (n as WindTurbine).state[2]
	return 0.0


## Whether [param at] (world) is up in the nacelle of one of the turbines or on its roof.
static func carries(at: Vector3) -> bool:
	return _all.any(func(w: WindTurbine) -> bool: return w.aboard(at))


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _build(root: Node3D) -> void:
	add_to_group(GROUP)
	_facing = atan2(transform.basis.z.x, transform.basis.z.z)
	add_child(_top)
	_top.add_child(_rotor)
	_rotor.position = HUB
	for part: String in NACELLE:
		WindTurbineParts.mesh(root, part, _top, 0.0, NEAR_M)
	_snow = _top.get_node_or_null("gondel_schnee") as Node3D
	for part: String in ROTOR:
		var holder: Node3D = _rotor
		if part == "scheibe":
			_fast = Node3D.new()
			_fast.position = HUB
			_top.add_child(_fast)
			holder = _fast
		WindTurbineParts.mesh(root, part, holder, 0.0, NEAR_M if part == "nabe" else INSIDE_M)
	for i: int in 3:
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 3.0
		_rotor.add_child(arm)
		_blades.append(WindTurbineParts.mesh(root, BLADE, arm, 0.0, NEAR_M))
	WindTurbineParts.mesh(root, "gondel_weit", _top, NEAR_M, FAR_M)
	_far_rotor = WindTurbineParts.mesh(root, "rotor_weit", _rotor, NEAR_M, FAR_M)
	_top.add_child(WindTurbineParts.hull(root, HULL))
	_add_fittings()
	_show()


func _add_fittings() -> void:
	for at: Vector3 in LAMPS:
		var l := OmniLight3D.new()
		l.position = at
		l.light_color = NeonPalette.LAMP_WARM
		l.light_energy = LAMP_ENERGY
		l.omni_range = 5.0
		l.visible = false
		_top.add_child(l)
		_lights.append(l)
	var dots: Array[Array] = []
	for at: Vector3 in WARNING:
		dots.append([at, WARNING_DOT])
	_warning = WorksLights.warning_node(dots)
	_top.add_child(_warning)
	_screens = WindTurbineScreens.new(self, _top)
	var plate := BoxMesh.new()
	plate.size = LID
	_lid = SnowShelter.lid_over(plate)
	_lid.position = LID_AT
	_lid.visible = false
	_top.add_child(_lid)


func _physics_process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_read_weather()
		_look_around()
	_seconds += delta
	var was := state[2]
	_listen()
	state = ClassDB.class_call_static(
		WorksState.NATIVE, &"wind_step", state, _levers(), delta, _wind, _seconds, _facing
	)
	var eased := _error * minf(delta / EASE_S, 1.0)
	_error -= eased
	state[0] += eased.x
	state[2] += eased.y
	_show()
	_carry(wrapf(state[2] - was, -PI, PI))


## Takes over what the server says; small differences fade.
func _listen() -> void:
	var said := WorksState.of(site)
	var number := int(said.get("folge", -1))
	if number == _news or not said.has("wind"):
		return
	var first := _news < 0
	_news = number
	var goal := PackedFloat64Array(said["wind"] as Array)
	if first:
		state = goal
		_error = Vector2.ZERO
		return
	_error = Vector2(wrapf(goal[0] - state[0], -PI, PI), wrapf(goal[2] - state[2], -PI, PI))
	for i: int in [1, 3, 4]:
		state[i] = goal[i]


func _levers() -> PackedInt32Array:
	var names: Dictionary = WorksState.layouts()[KEY]["windrad"]
	var out := PackedInt32Array()
	for lever: String in ["anlage", "bremse", "blatt", "gondel"]:
		out.append(int(WorksState.device(site, KEY, str(names[lever]))[1]))
	return out


func _read_weather() -> void:
	if not weather.is_valid():
		return
	var now: Array = weather.call()
	_wind = now[0]
	_seconds = now[1]
	_snow.visible = float(now[2]) > SNOW_FROM


func _show() -> void:
	_top.rotation.y = state[2]
	_rotor.rotation.z = state[0]
	_fast.rotation.z = fposmod(state[0] * GEAR, TAU)
	for b: Node3D in _blades:
		b.rotation.y = -deg_to_rad(state[3])
	if _read:
		_screens.show_state(state, _power, _wind)


## Lamps, displays and the sound, only for somebody near.
func _look_around() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var here := cam.global_position
	var top := here.distance_to(to_global(Vector3(0.0, HUB.y, 0.0)))
	var inside := aboard(here) and to_local(here).y < ROOF
	for l: OmniLight3D in _lights:
		l.visible = inside
	_keep_dry(inside)
	_warning.visible = fposmod(_seconds, BLINK_S) < BLINK_S * 0.5
	_read = _screens.is_near(here)
	if _read:
		_screens.write(_values())
	_voice = WindTurbineParts.sound(_voice, _top, top, state[1])


## The lid turns with the nacelle; on the roof it rains.
func _keep_dry(inside: bool) -> void:
	var turned := absf(angle_difference(_lid_yaw, state[2])) > LID_TURN
	if inside == _lid.visible and not (inside and turned):
		return
	_lid.visible = inside
	_lid_yaw = state[2]
	get_tree().call_group(SnowShelter.GROUP, &"renew")


func _values() -> String:
	var v: PackedFloat64Array = ClassDB.class_call_static(
		WorksState.NATIVE, &"wind_values", state[1], _wind
	)
	_power = v[1] / FULL_MW
	_screens.show_cabinet(v, _wind, _levers())
	var german := AssetLanguage.active() == "de"
	var out := "%.1f m/s\n%.2f MW\n%.1f %s" % [v[0], v[1], v[2], "U/min" if german else "rpm"]
	return out.replace(".", ",") if german else out


## The figure aboard turns with the nacelle.
func _carry(turn: float) -> void:
	var figure := InteriorHoist.figure as AvatarController
	if turn == 0.0 or figure == null or not is_instance_valid(figure):
		return
	if not aboard(figure.global_position):
		return
	var middle := global_position
	var arm := (figure.global_position - middle).rotated(Vector3.UP, turn)
	figure.global_position = middle + arm
	figure.yaw += turn
	if figure.camera != null:
		figure.camera.yaw += turn


## Whether [param at] (world) is in the nacelle, the hub or on the roof.
func aboard(at: Vector3) -> bool:
	return ABOARD.has_point(_top.global_transform.affine_inverse() * at)
