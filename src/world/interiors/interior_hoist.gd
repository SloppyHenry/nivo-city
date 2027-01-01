class_name InteriorHoist
extends InteriorLift
## Open hoist in a shaft one can see through: the cabin really rides past the height between its
## stops and carries the figure. Where it is, the server says ([WorksState]), so all players see
## the same ride. It comes by itself to somebody waiting at a gate; inside, the keypad sends it on.

## Inside of the cabin (half width and depth) without `halb` in the list, its wall height (m).
const HALF := Vector2(1.1, 0.95)
const WALL := 1.3
const FLOOR := 0.1
## A gate sinks this far to open (m).
const SINK := 1.33
## Waiting in front of a gate: this close (m), asked again after so long (s).
const WAIT_M := 1.9
const AGAIN_S := 12.0

## The figure on foot; it rides along.
## Null as soon as the figure is gone (in a car): a freed object must not reach a typed variable.
static var figure: Node3D:
	set(value):
		_figure = value
	get:
		return _figure if is_instance_valid(_figure) else null
static var _figure: Variant = null

var site := ""
var half := HALF
var stops: Array = []
var _cabin := Node3D.new()
var _gates: Array[Dictionary] = []
var _ends: Array[CollisionShape3D] = []
var _y := 0.0
var _asked := -1
var _asked_at := -INF


## Machinery of the model [param key], {} for a house with a normal elevator.
static func layout(key: String) -> Dictionary:
	return (WorksState.layouts().get(key, {}) as Dictionary).get("aufzug", {})


## [param parts]: {cabin: Mesh, gates: [{mesh, pos}]} of the model ([method parts_of]).
func set_up(key: String, parts: Dictionary, art: String) -> void:
	var plan := layout(key)
	stops = plan["halte"]
	if plan.has("halb"):
		half = Vector2(plan["halb"][0], plan["halb"][1])
	position = Vector3(plan["at"][0], 0.0, plan["at"][1])
	add_child(_cabin)
	_add_mesh(parts["kabine"], Vector3.ZERO).reparent(_cabin, false)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	_cabin.add_child(body)
	_box(body, Vector3(half.x * 2.0 + 0.1, FLOOR, half.y * 2.0 + 0.4), Vector3(0, -FLOOR * 0.5, 0))
	for sx: float in [-1.0, 1.0]:
		_box(
			body,
			Vector3(0.1, WALL, half.y * 2.0 + 0.1),
			Vector3(sx * (half.x + 0.05), WALL * 0.5, 0)
		)
	for sz: float in [-1.0, 1.0]:
		var at := Vector3(0, WALL * 0.5, sz * (half.y + 0.1))
		_ends.append(_box(body, Vector3(half.x * 2.0, WALL, 0.1), at))
	for g: Dictionary in parts["tore"]:
		var at: Vector3 = g["pos"] - position
		var leaf := _add_mesh(g["mesh"], at)
		var still := StaticBody3D.new()
		add_child(still)
		var shape := _box(
			still, Vector3(half.x * 2.0 + 0.2, WALL, 0.1), at + Vector3(0, WALL * 0.5, 0)
		)
		_gates.append({"leaf": leaf, "y": at.y, "side": signf(at.z), "shape": shape})
	panel = InteriorLiftPanel.new()
	panel.name = "Tastenfeld"
	panel.position = Vector3(half.x - 0.08, 1.25, 0.0)
	panel.rotation.y = -PI / 2
	_cabin.add_child(panel)
	panel.build(stops.size(), false, art)


## Cabin and gates among the nodes of [param root]; {} if something is missing.
static func parts_of(root: Node3D) -> Dictionary:
	var cabin := InteriorMesh.part(root, "_kabine_1")
	var gates := []
	for i: int in 16:
		for n: Node in root.find_children("*_lifttuer_e%d_1" % i, "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			gates.append({"mesh": mi.mesh, "pos": InteriorModel._local_pos(root, mi)})
	return {} if cabin == null or gates.is_empty() else {"kabine": cabin, "tore": gates}


func _ready() -> void:
	site = WorksState.id_of(_key_of_room(), (get_parent() as Node3D).global_position)
	_step()


func _key_of_room() -> String:
	var room := get_parent() as InteriorRoom
	return room.model.key if room != null and room.model != null else ""


func _process(_delta: float) -> void:
	_step()
	_come()


## Height of the cabin floor above the floor of the house (m).
func height() -> float:
	return _y


func contains(local_pos: Vector3) -> bool:
	var p := local_pos - position
	return absf(p.x) <= half.x and absf(p.z) <= half.y + 0.1 and absf(p.y - _y) < 1.0


## Sends the cabin to [param stop].
func call_to(stop: int) -> void:
	WorksState.send(site, stop)


## The stop somebody at [param local_pos] waits at, -1 for none.
func stop_at(local_pos: Vector3) -> int:
	var p := local_pos - position
	for i: int in _gates.size():
		var out := p.z * float(_gates[i]["side"])
		if absf(p.x) <= half.x and absf(p.y - float(_gates[i]["y"])) < 1.0:
			if out > half.y + 0.1 and out <= half.y + WAIT_M:
				return i
	return -1


func _step() -> void:
	var was := _y
	var pose := WorksState.pose(site, stops)
	var from := int(WorksState.of(site)["von"])
	var to := WorksState.goal(site)
	_y = pose[0]
	if figure != null and is_instance_valid(figure) and is_inside_tree() and _y != was:
		var p := (get_parent() as Node3D).to_local(figure.global_position) - position
		if absf(p.x) <= half.x and absf(p.z) <= half.y + 0.1 and absf(p.y - was) < 1.0:
			figure.position.y += _y - was
	_cabin.position.y = _y
	var side := 0.0
	for i: int in _gates.size():
		var g := _gates[i]
		var open := pose[2] if i == to else (pose[1] if i == from else 0.0)
		(g["leaf"] as Node3D).position.y = float(g["y"]) - SINK * open
		(g["shape"] as CollisionShape3D).disabled = open > 0.9
		if open > 0.9:
			side = float(g["side"])
	is_open = side != 0.0
	for i: int in 2:
		_ends[i].disabled = is_open and signf(side) == (-1.0 if i == 0 else 1.0)
	if panel != null:
		panel.set_state(from if pose[3] == 0.0 else to, to if pose[3] == 0.0 else -1)


## Calls the cabin for the figure waiting at a gate.
func _come() -> void:
	if figure == null or not is_instance_valid(figure):
		return
	var at := stop_at((get_parent() as Node3D).to_local(figure.global_position))
	if at < 0 or at == WorksState.goal(site):
		_asked = -1
		return
	var now := Time.get_ticks_msec() * 0.001
	if at != _asked or now - _asked_at > AGAIN_S:
		_asked = at
		_asked_at = now
		call_to(at)


static func _box(body: PhysicsBody3D, size: Vector3, at: Vector3) -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = size
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.position = at
	body.add_child(cs)
	return cs
