class_name WorksBoard
extends MeshInstance3D
## The living instruments of the control room: picture of the core, dials of the rods, gauges,
## lamps and message boards. They show what the works do ([WorksState]): power as it rises and
## falls, the rods and the alarm; the light of the room follows its switch and turns red in the
## alarm. One mesh and one draw call, only while somebody is near. A probe without a picture
## keeps the light of the sky out of the room.

const SHADER: Shader = preload("res://src/world/works/works_board.gdshader")
## Model -> the mesh with its fields, in the axes of the model.
const BOARDS: Dictionary[String, String] = {
	"kraftwerk/kw_kontrolle": "res://assets/models/innen/kraftwerk/kw_warte_anzeige.glb",
}
const POWER := "leistung"
const RODS := "staebe"
const LAMPS := "licht"
## Lights of rooms that are dimmed ([InteriorLights]), and where they keep their colour.
const LIGHTS := &"werkslicht"
const COLOR := &"farbe"
## Lights so close to the house belong to it (m).
const HOUSE_M := 30.0
const ALARMS: Array[String] = ["notabschaltung", "sirene"]
const FAR_M := 45.0
const ALARM_TONE := Color(1.0, 0.28, 0.16)
## The instruments still give some light when the lamps are out.
const DARKEST := 0.15
## Light of the room that comes from everywhere, with the lamps out and full on.
const AMBIENT_OUT := 0.06
const AMBIENT_FULL := 0.5
const EDGE := 0.6
## Lamps cast no shadows: those of the rooms next door would shine through the walls and keep
## this one bright. While somebody is here they reach only so far into it (m).
const SPILL := 1.0
const REACH := &"weite"
const LOOK_EVERY := 0.25
const FADE := 0.6
## Share of full power gained or lost in a second.
const PACE := 0.12

var _site := ""
var _key := ""
## Machine -> its levels, 0 to 1.
var _levels: Dictionary[String, Array] = {}
var _now: Dictionary[String, float] = {}
var _look: ShaderMaterial = null
var _probe: ReflectionProbe = null
var _box := AABB()
var _next := 0.0
## How far the lamps next door are held back, 0 to 1.
var _held := 0.0
var _others: Array[OmniLight3D] = []


## Hangs a board under [param parent] for every house among [param placed] that has one.
static func hang(parent: Node3D, placed: Array[GlbPlacement]) -> void:
	for p: GlbPlacement in placed:
		var key := WorksState.key_of(p)
		if BOARDS.has(key) and ResourceLoader.exists(BOARDS[key]):
			var out := WorksBoard.new()
			out._build(key, p.transform)
			parent.add_child(out)


func _build(key: String, at: Transform3D) -> void:
	_key = key
	_site = WorksState.id_of(key, at.origin)
	for plan: Dictionary in WorksState.plans(key):
		if str(plan["name"]) in [POWER, RODS, LAMPS]:
			_levels[str(plan["name"])] = plan.get("stufen", [])
	var scene := (load(BOARDS[key]) as PackedScene).instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	mesh = (found[0] as MeshInstance3D).mesh
	scene.free()
	_look = ShaderMaterial.new()
	_look.shader = SHADER
	material_override = _look
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = FAR_M
	transform = at
	_probe = ReflectionProbe.new()
	_probe.interior = true
	_probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_probe.cull_mask = 0
	_probe.intensity = 0.0
	_box = mesh.get_aabb().grow(EDGE)
	_probe.position = _box.get_center()
	_probe.size = _box.size
	add_child(_probe)


## A lamp of a dimmed room, once it is made.
static func join(light: OmniLight3D, plan: Dictionary) -> void:
	light.add_to_group(Observatory.LAMPS)
	if float(plan.get("licht", 1.0)) < 1.0:
		light.set_meta(COLOR, light.light_color)
		light.add_to_group(LIGHTS)


## The level the machine [param name] heads for, 0 to 1.
func goal(name: String) -> float:
	var to := int(WorksState.device(_site, _key, name)[1])
	var levels: Array = _levels.get(name, [])
	return float(levels[to]) if to < levels.size() else 1.0


func alarmed() -> bool:
	return ALARMS.any(
		func(name: String) -> bool: return int(WorksState.device(_site, _key, name)[1]) == 1
	)


func _process(delta: float) -> void:
	for name: String in _levels:
		var pace := PACE if name == POWER else PACE * 4.0
		_now[name] = move_toward(_now.get(name, goal(name)), goal(name), pace * delta)
	var alarm := alarmed()
	var lamps: float = _now.get(LAMPS, 1.0)
	_look.set_shader_parameter(&"power", _now.get(POWER, 1.0))
	LivePicture.show_power(_now.get(POWER, 1.0))
	_look.set_shader_parameter(&"rods", _now.get(RODS, 0.5))
	_look.set_shader_parameter(&"lamps", lamps)
	_look.set_shader_parameter(&"alarm", 1.0 if alarm else 0.0)
	_probe.ambient_color = ALARM_TONE if alarm else NeonPalette.LAMP_WARM
	_probe.ambient_color_energy = lerpf(AMBIENT_OUT, AMBIENT_FULL, lamps)
	var near := lights()
	for light: OmniLight3D in near:
		var tone: Color = light.get_meta(COLOR)
		light.light_color = (ALARM_TONE if alarm else tone) * maxf(lamps, DARKEST)
	_hold_back(near, delta)


## The dimmed lamps of this house, while somebody is in it.
func lights() -> Array[OmniLight3D]:
	var out: Array[OmniLight3D] = []
	for node: Node in get_tree().get_nodes_in_group(LIGHTS):
		var light := node as OmniLight3D
		if light.global_position.distance_to(global_position) < HOUSE_M:
			out.append(light)
	return out


## Whether somebody looks from inside the room.
func is_entered() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and _box.has_point(to_local(cam.global_position))


func _hold_back(own: Array[OmniLight3D], delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = LOOK_EVERY
		_others.clear()
		for node: Node in (
			own[0].get_parent().find_children("*", "OmniLight3D", true, false) if own else []
		):
			if not node.is_in_group(LIGHTS):
				_others.append(node as OmniLight3D)
	var wanted := 1.0 if not own.is_empty() and is_entered() else 0.0
	if _held == 0.0 and wanted == 0.0:
		return
	_held = move_toward(_held, wanted, delta / FADE)
	for light: OmniLight3D in _others:
		if is_instance_valid(light):
			if not light.has_meta(REACH):
				light.set_meta(REACH, light.omni_range)
			var full: float = light.get_meta(REACH)
			light.omni_range = lerpf(
				full, short_reach(_box, to_local(light.global_position), full), _held
			)


## Reach of a lamp at [param at] outside of [param room] that ends just inside of it.
static func short_reach(room: AABB, at: Vector3, full: float) -> float:
	var way := (room.position - at).max(at - room.end).max(Vector3.ZERO).length()
	return minf(full, way + SPILL)
