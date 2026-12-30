@warning_ignore_start(
	"untyped_declaration", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument"
)
extends RefCounted
## Which scripts take the time of a frame (for `player_cost.gd`).


## The scripts that take longest: all nodes of one script stand still for a while, compared
## with the frames right before and after, several times.
static func run(tree: SceneTree) -> void:
	var by := {}
	for n: Node in tree.root.find_children("*", "", true, false):
		var script := n.get_script() as Script
		if script == null or not (n.is_processing() or n.is_physics_processing()):
			continue
		var key := script.resource_path.get_file()
		by[key] = by.get(key, []) + [[n, n.is_processing(), n.is_physics_processing()]]
	var saved := {}
	for round: int in 3:
		for key: String in by:
			var before := await _pace(tree)
			_run_scripts(by[key], false)
			var off := await _pace(tree)
			_run_scripts(by[key], true)
			saved[key] = saved.get(key, []) + [(before + await _pace(tree)) * 0.5 - off]
	var rows := []
	for key: String in by:
		saved[key].sort()
		rows.append([saved[key][1], key, by[key].size()])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("COST scripts: %d kinds" % by.size())
	for r: Array in rows.slice(0, 20):
		print("COST   %5.2f ms  %s x%d" % r)


static func _run_scripts(nodes: Array, on: bool) -> void:
	for w: Array in nodes:
		if is_instance_valid(w[0]):
			w[0].set_process(on and w[1])
			w[0].set_physics_process(on and w[2])


## Mean time of a frame without the slowest and fastest (ms).
static func _pace(tree: SceneTree) -> float:
	await tree.process_frame
	var all := []
	var t := Time.get_ticks_usec()
	for i: int in 10:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		all.append((now - t) / 1000.0)
		t = now
	all.sort()
	return all.slice(2, 8).reduce(func(x: float, y: float) -> float: return x + y) / 6.0
