extends RefCounted
## Parts of the picture and of the simulation `scene_cost.gd` can switch off one by one.

## Part -> name patterns of nodes below Scene3D that are hidden.
const HIDE := {
	"figuren": ["Citizens"],
	"verkehr": ["Vehicles"],
	"parkautos": ["ParkedCars*"],
	"laternen": ["StreetLamps"],
	"ampeln": ["TrafficLights"],
	"moebel": ["StreetFurniture"],
	"haeuser": ["Buildings"],
	"strassen": ["Streets"],
	"gras": ["GrassField*"],
}
## Part -> property of the environment that is set to false.
const ENVIRONMENT := {
	"volnebel": &"volumetric_fog_enabled",
	"nebel": &"fog_enabled",
	"ssao": &"ssao_enabled",
	"ssr": &"ssr_enabled",
	"glow": &"glow_enabled",
	"farbkorrektur": &"adjustment_enabled",
}
## Part -> nodes whose scripts rest (still drawn).
const REST := {"sim_figuren": ["Citizens"], "sim_verkehr": ["Vehicles", "TrafficLightController"]}
const OTHER: Array[String] = [
	"lampenlicht",
	"lampenschatten",
	"mondschatten",
	"hud",
	"alles_sim",
	"halbe_aufloesung",
	"bild3d",
	"verdeckung",
	"ssr_kurz"
]

var _scene: Node
var _world: Node3D
var _sv: SubViewport
var _env: Environment
var _was := {}
## Script file name -> its nodes that work every frame ([method scripts]).
var _scripted := {}


func _init(scene: Node) -> void:
	_scene = scene
	_sv = scene.get_node("PixelViewport/SubViewport") as SubViewport
	_world = _sv.get_node("Scene3D") as Node3D
	_env = (_world.get_node("NightEnvironment") as WorldEnvironment).environment


func names() -> Array:
	return HIDE.keys() + ENVIRONMENT.keys() + REST.keys() + OTHER


func set_off(part: String, off: bool) -> void:
	if HIDE.has(part) or part.begins_with("node="):
		var patterns: Array = HIDE.get(part, [part.trim_prefix("node=")])
		for n: Node in _find(patterns):
			_swap(n, &"visible", false, off)
	elif ENVIRONMENT.has(part):
		_swap(_env, ENVIRONMENT[part], false, off)
	elif part.begins_with("script="):
		for n: Node in _scripted.get(part.trim_prefix("script="), []):
			if is_instance_valid(n):
				_swap(n, &"process_mode", Node.PROCESS_MODE_DISABLED, off)
	elif REST.has(part):
		for n: Node in _find(REST[part]):
			_swap(n, &"process_mode", Node.PROCESS_MODE_DISABLED, off)
	else:
		_set_other(part, off)


func _set_other(part: String, off: bool) -> void:
	match part:
		"lampenlicht":
			for l: Node in _world.find_children("*", "OmniLight3D", true, false):
				_swap(l, &"visible", false, off)
		"lampenschatten":
			for l: Node in _world.find_children("*", "OmniLight3D", true, false):
				_swap(l, &"shadow_enabled", false, off)
		"mondschatten":
			_swap(_world.get_node("NightEnvironment/MoonLight"), &"shadow_enabled", false, off)
		"hud":
			for l: Node in _scene.find_children("*", "CanvasLayer", true, false):
				_swap(l, &"visible", false, off)
		"alles_sim":
			_swap(_scene, &"process_mode", Node.PROCESS_MODE_DISABLED, off)
		"halbe_aufloesung":
			_swap(_sv, &"size", _sv.size / 2, off)
		"bild3d":
			_swap(_sv, &"render_target_update_mode", SubViewport.UPDATE_DISABLED, off)
		"ssr_kurz":
			_swap(_env, &"ssr_max_steps", 24, off)
		"verdeckung":
			_swap(_sv, &"use_occlusion_culling", false, off)
		_:
			printerr("COST unknown part ", part)


## Sets [param property] and remembers the old value, or puts the old value back.
func _swap(on: Object, property: StringName, value: Variant, off: bool) -> void:
	var key := "%d/%s" % [on.get_instance_id(), property]
	if off:
		_was[key] = on.get(property)
		on.set(property, value)
	elif _was.has(key):
		on.set(property, _was[key])
		_was.erase(key)


func _find(patterns: Array) -> Array[Node]:
	var out: Array[Node] = []
	for p: String in patterns:
		out.append_array(_world.find_children(p, "", true, false))
	return out


## Lists what stands in the world: children of the 3D scene with their number of drawables.
func dump() -> void:
	for holder: Node in [_world, _world.get_node("CityLife")]:
		for n: Node in holder.get_children():
			var shown := n.find_children("*", "GeometryInstance3D", true, false).size()
			print("COST node %s/%s (%s) geometry=%d" % [holder.name, n.name, n.get_class(), shown])


## Parts "script=<file>" for every script with nodes that work each frame, most nodes first.
## Resting a node also rests its children: big holders are left out.
func scripts() -> Array:
	_scripted.clear()
	for n: Node in _scene.find_children("*", "", true, false):
		var code := n.get_script() as Script
		if code == null or not (n.is_processing() or n.is_physics_processing()):
			continue
		if not n.can_process() or n in [_scene, _world, _sv]:
			continue
		var key := code.resource_path.get_file().get_basename()
		(_scripted.get_or_add(key, []) as Array).append(n)
	var keys := _scripted.keys()
	keys.sort_custom(
		func(a: String, b: String) -> bool:
			return (_scripted[a] as Array).size() > (_scripted[b] as Array).size()
	)
	for k: String in keys:
		print("COST script %s nodes=%d" % [k, (_scripted[k] as Array).size()])
	return keys.map(func(k: String) -> String: return "script=" + k)
