class_name DiveGear
extends Node3D
## Diving gear of an [Avatar], worn as accessories: mask and snorkel per head form, tank with
## regulator and fins on the skeleton, lamp and underwater scooter in the hand. Fins, lamp and
## scooter only show in the water ([member always] shows them on land too).

const DIR := "res://assets/models/nivopixelv2/tauchen/"
const HOLD_FILE := DIR + "befestigung.json"
const MASK := "tauchermaske"
const SNORKEL := "schnorchel"
const TANK := "tauchflasche"
const FINS := "flossen"
const LAMP := "tauchlampe"
const SCOOTER := "unterwasser_scooter"
const IDS: Array[String] = [MASK, SNORKEL, TANK, FINS, LAMP, SCOOTER]
## Accessories on the back that the tank replaces.
const BACK: Array[String] = ["rucksack", "kuriertasche"]
## Revolutions per second of the propeller: idling and towing.
const SPIN_IDLE := 0.6
const SPIN_TOW := 5.0
## Beam of lamp and scooter: range (m), half angle (degrees), energy, fade-out distance (m).
const BEAM_RANGE := 14.0
const BEAM_ANGLE := 26.0
const BEAM_ENERGY := 5.0
const BEAM_FAR := 45.0

static var _hold: Dictionary = {}

## Shows fins, lamp and scooter on land as well (editor stage).
var always := false:
	set(on):
		always = on
		_show(_wet)
var _motion: AvatarMotion
var _nodes: Array[Node] = []
var _in_hand: Node3D
var _propeller: Node3D
var _fins: Array[Node3D] = []
var _shoes: Array[Node3D] = []
var _wet := false


## Headwear [param cfg] shows: none over a diving mask.
static func hat_of(cfg: AvatarConfig) -> String:
	return "keine" if cfg.accessories.has(MASK) else str(cfg.parts.get("kopfbedeckung", "keine"))


## Whether the gear of [param cfg] takes the place of accessory [param acc].
static func hides(acc: String, cfg: AvatarConfig) -> bool:
	return BACK.has(acc) and cfg.accessories.has(TANK)


## Whether the avatar profile [param profile] carries the scooter.
static func tows(profile: Dictionary) -> bool:
	var worn: Variant = profile.get("accessoires", [])
	return worn is Array and (worn as Array).has(SCOOTER)


## Tool that decides the water clips ([SwimMotion]): the scooter before the lamp, "" for none.
static func tool_of(cfg: AvatarConfig) -> String:
	for id: String in [SCOOTER, LAMP]:
		if cfg.accessories.has(id):
			return id
	return ""


## Puts the gear of [param cfg] on the figure with [param skeleton].
func mount(skeleton: Skeleton3D, motion: AvatarMotion, cfg: AvatarConfig) -> void:
	_clear()
	_motion = motion
	motion.water_tool = tool_of(cfg)
	motion.water_fins = cfg.accessories.has(FINS)
	if skeleton == null:
		return
	var worn := cfg.accessories
	var head := V2Mapping.head_key(str(cfg.parts.get("kopf", "crt")))
	var holder := skeleton.find_child("HeadHolder", true, false)
	if holder != null and worn.has(MASK):
		_add(holder, _spawn("maske_" + head))
	# Snorkel and regulator both sit at the mouth.
	if holder != null and worn.has(SNORKEL) and not worn.has(TANK):
		_add(holder, _spawn("schnorchel_" + head))
	if worn.has(TANK):
		_skin(skeleton, "tauchflasche")
		_skin(skeleton, "atemregler_" + head)
	if worn.has(FINS):
		_fins = _skin(skeleton, "flossen")
		for n: Node in skeleton.find_children("Schuh_*", "MeshInstance3D", true, false):
			_shoes.append(n as Node3D)
	if not motion.water_tool.is_empty():
		_grip(skeleton, motion.water_tool)
	_show(_wet)
	set_process(not _fins.is_empty() or _in_hand != null)


func _ready() -> void:
	set_process(not _fins.is_empty() or _in_hand != null)


func _process(delta: float) -> void:
	var wet := _motion != null and SwimClips.WITH_GEAR.has(_motion.water_clip())
	if wet != _wet:
		_show(wet)
	if wet and is_instance_valid(_propeller):
		var towing := _motion.water_clip() != SwimClips.SCOOTER_IDLE
		_propeller.rotate_object_local(
			Vector3.BACK, TAU * delta * (SPIN_TOW if towing else SPIN_IDLE)
		)


func _show(wet: bool) -> void:
	_wet = wet
	var shown := wet or always
	for f: Node3D in _fins:
		f.visible = shown
	for s: Node3D in _shoes:
		if is_instance_valid(s):
			s.visible = not shown
	if is_instance_valid(_in_hand):
		_in_hand.visible = shown


## Hangs the skinned meshes of [param file] on [param skeleton].
func _skin(skeleton: Skeleton3D, file: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var scene := _spawn(file)
	if scene == null:
		return out
	for n: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := n as MeshInstance3D
		mesh.owner = null
		mesh.get_parent().remove_child(mesh)
		_add(skeleton, mesh)
		mesh.skeleton = NodePath("..")
		out.append(mesh)
	scene.free()
	return out


## Puts [param id] into the right hand and lights its beam.
func _grip(skeleton: Skeleton3D, id: String) -> void:
	var entry: Dictionary = (_holds().get("geraete", {}) as Dictionary).get(id, {})
	var item := _spawn(id)
	if item == null or entry.is_empty():
		return
	var arm := (skeleton.get_parent() as Node3D).scale.x if skeleton.get_parent() is Node3D else 1.0
	var at: Array = entry["ort_m"]
	var q: Array = entry["drehung_xyzw"]
	var turn := Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized())
	var size := float(entry["massstab"]) / arm
	var hand := BoneAttachment3D.new()
	hand.bone_name = str(entry["knochen"])
	_add(skeleton, hand)
	hand.add_child(item)
	item.transform = Transform3D(
		turn.scaled(Vector3.ONE * size), Vector3(at[0], at[1], at[2]) / arm
	)
	_in_hand = hand
	_propeller = item.find_child("scooter_propeller", true, false) as Node3D
	var lens := item.find_child("lichtpunkt", true, false)
	if lens != null:
		lens.add_child(_beam())


static func _beam() -> SpotLight3D:
	var light := SpotLight3D.new()
	light.name = "Strahl"
	light.light_color = NeonPalette.MOON
	light.light_energy = BEAM_ENERGY
	light.spot_range = BEAM_RANGE
	light.spot_angle = BEAM_ANGLE
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = BEAM_FAR
	return light


func _add(parent: Node, node: Node) -> void:
	if node == null:
		return
	parent.add_child(node)
	_nodes.append(node)


func _clear() -> void:
	# Untyped: a new body may have freed the old skeleton with everything on it.
	for n: Variant in _nodes:
		if not is_instance_valid(n):
			continue
		var node := n as Node
		# The rig takes the old head's parts off by itself.
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	_nodes.clear()
	for s: Variant in _shoes:
		if is_instance_valid(s):
			(s as Node3D).visible = true
	_shoes.clear()
	_fins.clear()
	_in_hand = null
	_propeller = null


static func _spawn(file: String) -> Node3D:
	var packed := load(DIR + file + ".glb") as PackedScene
	return packed.instantiate() as Node3D if packed != null else null


static func _holds() -> Dictionary:
	if _hold.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HOLD_FILE))
		_hold = data as Dictionary if data is Dictionary else {}
	return _hold
