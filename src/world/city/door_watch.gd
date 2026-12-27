class_name DoorWatch
extends Node
## Wakes the door holders of the city ([EntranceDoors], [RevolvingDoors]) only while the figure on
## foot is near one of their doors. A city has over a thousand holders; each asking every frame
## whether somebody comes cost several milliseconds. A holder goes back to rest by itself.

const NODE_NAME := &"DoorWatch"
## Checks again once the figure has moved this far (m).
const STEP := 1.0

var _holders: Array[Node3D] = []
var _centers: PackedVector2Array = []
## Squared distance to the center below which a holder works.
var _reach: PackedFloat32Array = []
## Index -> holder of those that work right now.
var _awake: Dictionary[int, Node3D] = {}
var _last := Vector2.INF


## The watch of [param city], created on first use.
static func of(city: Node) -> DoorWatch:
	var found := city.get_node_or_null(NodePath(NODE_NAME)) as DoorWatch
	if found == null:
		found = DoorWatch.new()
		found.name = NODE_NAME
		city.add_child(found)
	return found


## Lets [param holder] rest until the figure is within [param trigger] m of one of
## [param doors] (positions in the city).
func add(holder: Node3D, doors: PackedVector3Array, trigger: float) -> void:
	var box := Rect2(Vector2(doors[0].x, doors[0].z), Vector2.ZERO)
	for p: Vector3 in doors:
		box = box.expand(Vector2(p.x, p.z))
	var reach := box.size.length() * 0.5 + trigger + STEP
	_holders.append(holder)
	_centers.append(box.get_center())
	_reach.append(reach * reach)
	_last = Vector2.INF
	holder.set_process(false)


func _process(_delta: float) -> void:
	update(RevolvingDoors.focus)


## Wakes every holder near [param focus]; the others rest once their doors stand still.
func update(focus: Vector3) -> void:
	var at := Vector2(focus.x, focus.z)
	if not at.is_finite():
		_last = Vector2.INF
	elif at.distance_squared_to(_last) >= STEP * STEP:
		_last = at
		_wake()
	for i: int in _awake.keys():
		if not is_instance_valid(_awake[i]):
			_awake.erase(i)
		elif _awake[i].get(&"idle") and not _near(i):
			_awake[i].set_process(false)
			_awake.erase(i)


func _near(i: int) -> bool:
	return _last.is_finite() and _last.distance_squared_to(_centers[i]) <= _reach[i]


func _wake() -> void:
	var dead := false
	for i: int in _holders.size():
		if not is_instance_valid(_holders[i]):
			dead = true
		elif _near(i):
			_holders[i].set_process(true)
			_awake[i] = _holders[i]
	if dead:
		_compact()


## Forgets holders that are gone ([NearStages] drops those far away).
func _compact() -> void:
	var awake: Dictionary[int, Node3D] = {}
	var keep := 0
	for i: int in _holders.size():
		if not is_instance_valid(_holders[i]):
			continue
		_holders[keep] = _holders[i]
		_centers[keep] = _centers[i]
		_reach[keep] = _reach[i]
		if _awake.has(i):
			awake[keep] = _holders[i]
		keep += 1
	_holders.resize(keep)
	_centers.resize(keep)
	_reach.resize(keep)
	_awake = awake
