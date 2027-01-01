class_name WorksMachines
extends Node3D
## The machines of the works on the map: cranes, rakes, levers and the shaft of the turbine as
## parts that move, and their sounds. Where they are, the server says ([WorksState]), so everyone
## sees the same. The near stage of the city and the rooms leave these parts out.

const NAME := "Werksgeraete"
## Parts are shown and sounds are made up to here (m).
const FAR_M := 170.0
const HEAR_M := 45.0
const SIREN_M := 450.0
const LOOK_EVERY := 0.25
## Machines of one power station stand within this distance (m).
const SAME_WORKS := 700.0
const LIGHT_RANGE := 90.0
## Ladders are looked for this close to the middle of their model (m).
const LADDER_NEAR_M := 12.0


## One machine on the map.
class Machine:
	var key := ""
	var site := ""
	var index := 0
	var plan: Dictionary = {}
	var place := Transform3D()
	## Part -> [node, its place in the model].
	var parts: Dictionary[String, Array] = {}
	var level := 0.0
	var turned := 0.0
	var voice: AudioStreamPlayer3D = null

	## The desk in the world; `mit` is one that turns with the machine it names.
	func desk() -> Vector3:
		var at := WorksState.vec(plan["at"])
		if plan.has("mit"):
			at = WorksState.vec(plan["ort"])
			var turn := WorksState.named_pose(site, key, str(plan["mit"]))[2]
			at = at.rotated(Vector3.UP, deg_to_rad(turn))
		if bool(plan.get("an_gondel", false)):
			var tree := Engine.get_main_loop() as SceneTree
			at = at.rotated(Vector3.UP, WindTurbine.yaw_of(tree, site))
		return place * at

	func label() -> String:
		return str(plan["name"])

	func stand() -> Array:
		return WorksState.device(site, key, label())

	func pose() -> PackedFloat64Array:
		return WorksState.device_pose(site, key, index)

	func moving() -> bool:
		return pose()[3] < 1.0

	## What the use key does here; "" while there is nothing to do.
	func verb() -> String:
		var texts: Array = plan.get("texte", [])
		var to := int(stand()[1])
		return str(texts[to]) if to < texts.size() and not moving() else ""


var machines: Array[Machine] = []
## Ladders to climb ([WorksLadder]): {plan, place, site}.
var ladders: Array[Dictionary] = []
var _stamp := ""
var _look := 0.0
var _near: Array[Machine] = []


## The machines among [param placed]; nothing for a server or without the library.
static func attach(life: CityLife, placed: Array[GlbPlacement]) -> void:
	if life.server or not ClassDB.class_exists(WorksState.NATIVE):
		return
	var node := life.get_node_or_null(NAME) as WorksMachines
	if node == null:
		node = WorksMachines.new()
		node.name = NAME
		life.add_child(node)
	node.place(placed)


## Endings of the nodes that move in the model [param key].
static func part_names(key: String) -> PackedStringArray:
	var out := PackedStringArray()
	for plan: Dictionary in WorksState.plans(key):
		for field: String in ["teile", "dreht"]:
			for part: String in plan.get(field, {}):
				out.append("_" + part)
	return out + WindTurbine.part_names(key) + Observatory.part_names(key)


func place(placed: Array[GlbPlacement]) -> void:
	var mine: Array[GlbPlacement] = []
	for p: GlbPlacement in placed:
		if not WorksState.plans(WorksState.key_of(p)).is_empty():
			mine.append(p)
	var stamp := WorksState.stamp(mine)
	if stamp == _stamp:
		return
	_stamp = stamp
	machines.clear()
	ladders.clear()
	_near.clear()
	for n: Node in get_children():
		n.queue_free()
	for p: GlbPlacement in mine:
		_build(p)
	WorksBoard.hang(self, mine)
	WindTurbine.hang(self, mine)
	Observatory.hang(self, mine)
	_look = 0.0


func _build(p: GlbPlacement) -> void:
	var key := WorksState.key_of(p)
	var scene := load(BuildingAssets.path(key)) as PackedScene
	if scene == null:
		return
	var root := scene.instantiate() as Node3D
	for raw: Dictionary in WorksState.layouts()[key].get("leitern", []):
		var id := WorksState.id_of(key, p.transform.origin)
		ladders.append({"plan": raw, "place": p.transform, "site": id})
	var plans := WorksState.plans(key)
	for i: int in plans.size():
		var m := Machine.new()
		m.key = key
		m.site = WorksState.id_of(key, p.transform.origin)
		m.index = i
		m.plan = plans[i]
		m.place = p.transform
		for field: String in ["teile", "dreht"]:
			for part: String in m.plan.get(field, {}):
				_add_part(m, root, part)
		_add_guard(m)
		m.level = _target(m)
		machines.append(m)
		_show(m)
	root.free()


func _add_part(m: Machine, root: Node3D, part: String) -> void:
	for n: Node in root.find_children("*_" + part, "MeshInstance3D", true, false):
		var from := n as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.mesh = from.mesh
		mi.visibility_range_end = float(m.plan.get("sicht_m", FAR_M))
		InteriorLook.apply(mi)
		add_child(mi)
		m.parts[part] = [mi, InteriorModel._local_pos(root, from)]
		if m.plan.has("licht"):
			mi.add_child(_beam(from.mesh.get_aabb().get_center()))
		return


## Rakes and gates in the water: what lies behind stays shut off, wherever the part is.
func _add_guard(m: Machine) -> void:
	if not bool(m.plan.get("fest", false)):
		return
	for part: String in m.parts:
		var mi := m.parts[part][0] as MeshInstance3D
		var box := mi.mesh.get_aabb()
		var shape := BoxShape3D.new()
		shape.size = box.size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		var body := StaticBody3D.new()
		var at: Vector3 = m.parts[part][1]
		body.transform = m.place * Transform3D(Basis(), at + box.get_center())
		body.add_child(cs)
		add_child(body)


static func _beam(at: Vector3) -> SpotLight3D:
	var out := SpotLight3D.new()
	out.position = at
	out.rotation.x = deg_to_rad(-14.0)
	out.light_color = NeonPalette.LAMP_WARM
	out.light_energy = 6.0
	out.spot_range = LIGHT_RANGE
	out.spot_angle = 14.0
	out.distance_fade_enabled = true
	out.distance_fade_begin = FAR_M
	return out


func _process(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_sort_near()
	for m: Machine in _near:
		_run(m, delta)


func _sort_near() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var here := cam.global_position
	var out: Array[Machine] = []
	for m: Machine in machines:
		var far := here.distance_to(m.desk())
		if far < (SIREN_M if str(m.plan.get("ton", "")) == "sirene" else FAR_M):
			out.append(m)
		elif m.voice != null:
			m.voice.queue_free()
			m.voice = null
	_near = out


func _run(m: Machine, delta: float) -> void:
	var target := _target(m)
	m.level = move_toward(m.level, target, delta / float(m.plan.get("anlauf_s", 1.0)))
	m.turned = fposmod(m.turned + m.level * float(m.plan.get("drehzahl", 0.0)) * delta, TAU)
	if not m.parts.is_empty():
		_show(m)
	_sound(m)


## How strongly the machine runs, 0 to 1.
func _target(m: Machine) -> float:
	var spots := (m.plan["stellungen"] as Array).size()
	if str(m.plan.get("ton", "")) == "kran":
		return 1.0 if m.moving() else 0.0
	var to := int(m.stand()[1])
	var levels: Array = m.plan.get("stufen", [])
	var out := float(levels[to]) if to < levels.size() else float(to) / maxf(spots - 1, 1)
	if m.plan.has("folgt"):
		out *= _level_of(str(m.plan["folgt"]), m.place.origin)
	return out


## Level of the nearest machine [param label] of the works around [param at]; 1 without one.
func _level_of(label: String, at: Vector3) -> float:
	var best := SAME_WORKS
	var out := 1.0
	for m: Machine in machines:
		var far := m.place.origin.distance_to(at)
		if m.label() == label and far < best:
			best = far
			out = _target(m)
	return out


func _show(m: Machine) -> void:
	var pose := m.pose()
	for part: String in m.parts:
		var node := m.parts[part][0] as Node3D
		var at: Vector3 = m.parts[part][1]
		node.transform = m.place * part_place(m.plan, part, at, pose, m.turned)


## Where [param part] of the machine [param plan] is in the model; it rests at [param at].
static func part_place(
	plan: Dictionary, part: String, at: Vector3, pose: PackedFloat64Array, turned: float
) -> Transform3D:
	var spin: Dictionary = plan.get("dreht", {})
	if spin.has(part):
		return Transform3D(Basis(WorksState.vec(spin[part]), turned), at)
	var share := WorksState.vec(plan["teile"][part])
	var way := Vector3(pose[0], pose[1], pose[2]) * share
	if not plan.has("achse"):
		return Transform3D(Basis(), at + way)
	var basis := Basis(WorksState.vec(plan["achse"]), deg_to_rad(way.z))
	var hub := WorksState.vec(plan["pol"]) if plan.has("pol") else at
	return Transform3D(basis, hub + basis * (at + Vector3(way.x, way.y, 0.0) - hub))


func _sound(m: Machine) -> void:
	var kind := str(m.plan.get("ton", ""))
	if kind.is_empty():
		return
	if m.level <= 0.01:
		if m.voice != null:
			m.voice.queue_free()
			m.voice = null
		return
	if m.voice == null:
		m.voice = AudioStreamPlayer3D.new()
		m.voice.stream = WorksTones.tone(kind)
		m.voice.bus = &"SFX"
		m.voice.unit_size = 30.0 if kind == "sirene" else 4.0
		m.voice.max_distance = SIREN_M if kind == "sirene" else HEAR_M
		m.voice.position = m.place * WorksState.vec(m.plan["tonort"])
		add_child(m.voice)
		m.voice.play()
	m.voice.volume_db = WorksTones.loudness(kind) + linear_to_db(maxf(m.level, 0.02))
	m.voice.pitch_scale = 0.6 + 0.4 * m.level if kind in ["turbine", "sirene"] else 1.0


## The machine whose desk somebody at [param at] can reach, null without one ([WorksReach]).
func at_desk(at: Vector3, reach: float, high: float) -> Machine:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return WorksReach.pick(_near, cam, at, Vector2(reach, high))
