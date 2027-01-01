class_name Observatory
extends Node3D
## The moving parts of the observatory: dome with its slit, telescope, dial and screens, the
## planetarium with its sky, the model of the planets and the lamps behind the light switches.
## Where they are, the server says ([WorksState]), so everyone sees the same. Buttons, windows and
## the meteorite are plain machines ([WorksMachines]).

const KEY := "wahrzeichen/sternwarte"
const PREFIX := "sternwarte_"
## Lights of rooms, wherever they are.
const LAMPS := &"raumlampen"
const COLOR := &"sternwartenfarbe"
## Holder -> its parts. The holders turn, the other parts stand at their place in the model.
const DOME: PackedStringArray = ["kuppel", "kuppeltor_l", "kuppeltor_r"]
const MOUNT: PackedStringArray = ["montierung", "tubus", "okular", "fokusrad"]
const INSIDE: PackedStringArray = [
	"anzeige_kuppel",
	"planeten_kurbel",
	"planetarium_himmel",
	"projektor_kugel",
	"schirm_mond",
	"schirm_saturn",
	"schirm_nebel",
	"schirm_komet",
	"planet_merkur",
	"planet_venus",
	"planet_erde",
	"planet_mars",
	"planet_ringplanet",
]
## Glowing lines and letters on the front; they go with the switch of the porch.
const SIGNS: PackedStringArray = ["neon_ring", "neon_sternbild", "schild"]
## All that shows from outside.
const OUTSIDE: PackedStringArray = [
	"kuppel", "kuppeltor_l", "kuppeltor_r", "neon_ring", "neon_sternbild", "schild"
]
## Ribs and shutters on the shell of the mid and far stage, which have no others.
const FAR := "kuppel_weit"
const SCREENS: PackedStringArray = ["mond", "saturn", "nebel", "komet"]
## Turns of the planets compared with the earth.
const PLANETS: Dictionary[String, float] = {
	"planet_merkur": 4.1,
	"planet_venus": 1.6,
	"planet_erde": 1.0,
	"planet_mars": 0.53,
	"planet_ringplanet": 0.12,
}
const PLANET_PACE := 0.9
const SKY_PACE := 0.05
const CRANK := Vector3(-0.7071, 0.0, 0.7071)
## Normal of the desk below the dial.
const DIAL := Vector3(-0.309, 0.9511, 0.0)
## Room the dome with its shutters takes in the model; it turns, so the near mesh lacks it.
const DOME_BOX := AABB(Vector3(-6.75, 7.5, -6.87), Vector3(13.5, 7.17, 13.62))
## The dome is shown up to here (m): until the mid stage with its plain shell stands for sure, 75 m
## and [constant LodSwitch.HYSTERESIS]. Then the inner parts and the ribs for that shell.
const NEAR_M := 95.0
const INSIDE_M := 45.0
const FAR_M := 4000.0
const LOOK_EVERY := 0.25
## Seconds for a lamp to go on or out.
const FADE := 0.4
const SKY_GLOW := 1.1
const SKY_REST := Color(0.32, 0.32, 0.42)

var site := ""
var _dome := Node3D.new()
var _mount := Node3D.new()
var _parts: Dictionary[String, MeshInstance3D] = {}
var _rest: Dictionary[String, Transform3D] = {}
var _sky: StandardMaterial3D = null
## Room -> how bright its lamps are, 0 to 1.
var _bright: Dictionary[String, float] = {}
var _lamps: Array[OmniLight3D] = []
var _look := 0.0


## Puts the moving parts into the observatories among [param placed] below [param parent].
static func hang(parent: Node3D, placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		if WorksState.key_of(p) != KEY:
			continue
		var scene := load(BuildingAssets.path(KEY)) as PackedScene
		if scene == null:
			return
		var out := Observatory.new()
		out.transform = p.transform
		out.site = WorksState.id_of(KEY, p.transform.origin)
		var root := scene.instantiate() as Node3D
		out._build(root)
		root.free()
		parent.add_child(out)


## [param box] of the model [param key] with the dome on top; other houses stay as they are.
static func with_dome(key: String, box: AABB) -> AABB:
	return box.merge(DOME_BOX) if key == KEY else box


## Endings of the nodes this class moves in the model [param key].
static func part_names(key: String) -> PackedStringArray:
	var out := PackedStringArray()
	if key != KEY:
		return out
	for part: String in DOME + MOUNT + INSIDE + SIGNS + PackedStringArray([FAR]):
		out.append(PREFIX + part)
	return out


## Room of the house at [param at] (model): the name its light switch carries, "" outside.
static func room_at(at: Vector3) -> String:
	if Vector2(at.x, at.z).length() < 6.25:
		return "kuppelsaal" if at.y > 4.6 else "halle"
	if at.y > 4.6 or at.y < 0.0:
		return ""
	if absf(at.z) < 4.25 and absf(at.x) < 14.75:
		return "warte" if at.x > 0.0 else "planetarium"
	return "windfang" if absf(at.x) < 2.25 and at.z < 0.0 and at.z > -8.25 else ""


func _build(root: Node3D) -> void:
	add_child(_dome)
	add_child(_mount)
	_dome.position = _place(root, "kuppel")
	_mount.position = _place(root, "montierung")
	for part: String in DOME:
		_add(root, part, _dome, NEAR_M)
	for part: String in MOUNT:
		_add(root, part, _mount, INSIDE_M)
	for part: String in INSIDE:
		_add(root, part, self, INSIDE_M)
	for part: String in SIGNS:
		_add(root, part, self, FAR_M)
	_add(root, FAR, _dome, FAR_M).visibility_range_begin = NEAR_M
	_mount.add_child(_solid(_parts["montierung"].mesh))
	_sky = _parts["planetarium_himmel"].mesh.surface_get_material(0).duplicate()
	_parts["planetarium_himmel"].set_surface_override_material(0, _sky)
	_show(0.0)


static func _place(root: Node3D, part: String) -> Vector3:
	return InteriorModel._local_pos(root, root.find_child(PREFIX + part, true, false) as Node3D)


func _add(root: Node3D, part: String, holder: Node3D, to: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.mesh = (root.find_child(PREFIX + part, true, false) as MeshInstance3D).mesh
	mi.position = _place(root, part) - holder.position if holder != self else _place(root, part)
	mi.visibility_range_end = to
	if to == INSIDE_M:
		InteriorLook.apply(mi)
	elif part in SIGNS:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	_parts[part] = mi
	_rest[part] = mi.transform
	return mi


## The pier of the telescope blocks the way; it turns with the dome.
static func _solid(mesh: Mesh) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Huelle"
	body.sync_to_physics = false
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	return body


func _physics_process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_find_lamps()
	_show(delta)
	_shine(delta)


func _pose(machine: String) -> PackedFloat64Array:
	return WorksState.named_pose(site, KEY, machine)


## Position the machine [param machine] is in or goes to.
func goal(machine: String) -> int:
	return int(WorksState.device(site, KEY, machine)[1])


func _show(delta: float) -> void:
	var turn := deg_to_rad(_pose("kuppel")[2])
	_dome.rotation.y = turn
	_mount.rotation.y = turn
	_parts["tubus"].rotation.x = deg_to_rad(_pose("tubus")[2])
	var slit := Vector3(_pose("spalt")[0], 0.0, 0.0)
	_parts["kuppeltor_l"].position = _rest["kuppeltor_l"].origin - slit
	_parts["kuppeltor_r"].position = _rest["kuppeltor_r"].origin + slit
	_parts["fokusrad"].rotation.z = deg_to_rad(_pose("schaerfe")[2])
	var dial := Basis(DIAL.normalized(), turn + PI / 2.0)
	_parts["anzeige_kuppel"].basis = dial * _rest["anzeige_kuppel"].basis
	for i: int in SCREENS.size():
		_parts["schirm_" + SCREENS[i]].visible = goal("ziel") == i
	if goal("planeten") == 1:
		for part: String in PLANETS:
			_parts[part].rotate_y(delta * PLANET_PACE * PLANETS[part])
		_parts["planeten_kurbel"].rotate(CRANK, delta * 2.0)
	var runs := goal("vorfuehrung") == 1
	_sky.emission_energy_multiplier = SKY_GLOW if runs else 0.0
	_sky.albedo_color = Color.WHITE if runs else SKY_REST
	if runs:
		_parts["planetarium_himmel"].rotate_y(delta * SKY_PACE)
		_parts["projektor_kugel"].rotate_x(delta * SKY_PACE)


## Whether the lamps of [param room] are to be lit; during the show those of the planetarium are out.
func is_lit(room: String) -> bool:
	if room == "planetarium" and goal("vorfuehrung") == 1:
		return false
	return goal("schalter_" + room) == 0


func _find_lamps() -> void:
	_lamps.clear()
	for node: Node in get_tree().get_nodes_in_group(LAMPS):
		var lamp := node as OmniLight3D
		var room := room_at(to_local(lamp.global_position))
		if room.is_empty():
			continue
		if not lamp.has_meta(COLOR):
			lamp.set_meta(COLOR, [lamp.light_color, room])
		_lamps.append(lamp)


func _shine(delta: float) -> void:
	for room: String in ["windfang", "halle", "kuppelsaal", "planetarium", "warte"]:
		var to := 1.0 if is_lit(room) else 0.0
		_bright[room] = move_toward(_bright.get(room, to), to, delta / FADE)
	for part: String in SIGNS:
		_parts[part].visible = _bright["windfang"] > 0.0
	for lamp: OmniLight3D in _lamps:
		if is_instance_valid(lamp):
			var plain: Array = lamp.get_meta(COLOR)
			lamp.light_color = (plain[0] as Color) * _bright[plain[1]]


## Picture the telescope of [param at] shows (`mond` …), "" while the slit is shut.
static func picture(at: String) -> String:
	if WorksState.named_pose(at, KEY, "spalt")[0] < 0.7:
		return ""
	return SCREENS[int(WorksState.device(at, KEY, "ziel")[1])]


## How blurred the telescope of [param at] is, 0 to 1.
static func blur(at: String) -> float:
	return [0.0, 0.5, 1.0, 0.5][int(WorksState.device(at, KEY, "schaerfe")[1])]
