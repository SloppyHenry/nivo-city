extends Node
## Names the node whose `_process` stopped the picture (for `ride_cost.gd`): a probe hangs as first
## child below every running script and so runs right after it.

const SLOW_MS := 12.0
## Steps from here on are counted per node ([method report]).
const COUNT_MS := 4.0

static var _last := 0
## Slow steps of the frame that runs now, and of the one before.
static var _found: PackedStringArray = []
static var before := ""
## Node -> [steps from COUNT_MS on, longest, all together].
static var _counted := {}

var _name := ""


## Probes below all nodes of [param tree] that run a script, also below those to come.
static func watch(tree: SceneTree) -> void:
	for n: Node in tree.root.find_children("*", "", true, false):
		_put(n)
	tree.node_added.connect(func(n: Node) -> void: _later.call_deferred(weakref(n)))
	tree.process_frame.connect(_begin)


static func _later(ref: WeakRef) -> void:
	var n := ref.get_ref() as Node
	if n != null and n.is_inside_tree():
		_put(n)


static func _begin() -> void:
	_last = Time.get_ticks_usec()
	before = ", ".join(_found)
	_found.clear()


static func _put(n: Node) -> void:
	var script := n.get_script() as Script
	if script == null or not n.has_method(&"_process") or script.resource_path.contains("messung"):
		return
	var probe := new()
	probe._name = "%s (%s)" % [script.resource_path.get_file(), n.name]
	n.add_child(probe, false, Node.INTERNAL_MODE_FRONT)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	_last = now
	if ms > COUNT_MS:
		var c: Array = _counted.get_or_add(_name, [0, 0.0, 0.0])
		_counted[_name] = [int(c[0]) + 1, maxf(c[1], ms), float(c[2]) + ms]
	if ms > SLOW_MS:
		_found.append("%.0f ms %s" % [ms, _name])


## Prints the nodes that took long most often since the last call.
static func report() -> void:
	var names := _counted.keys()
	names.sort_custom(
		func(a: String, b: String) -> bool: return float(_counted[a][2]) > float(_counted[b][2])
	)
	for n: String in names.slice(0, 8):
		var c: Array = _counted[n]
		print("RIDE    steps over %.0f ms: %4d, longest %5.1f  %s" % [COUNT_MS, c[0], c[1], n])
	_counted.clear()
