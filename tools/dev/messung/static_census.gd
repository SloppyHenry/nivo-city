@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_cast")
extends RefCounted
## What the static variables of all scripts keep in memory: they outlive the scene, so after a
## game this is what the main menu still carries ([method print_all]). Meshes and pictures count
## with their data; what several variables share counts for the first.

const Census := preload("res://tools/dev/messung/memory_census.gd")
const DEEP := 12

static var _seen := {}


static func print_all(label: String) -> void:
	_seen.clear()
	var rows: Array[Array] = []
	var total := 0
	for path: String in _scripts("res://src"):
		var script := load(path) as GDScript
		var found := RegEx.create_from_string("(?m)^static var (\\w+)").search_all(
			script.source_code
		)
		for m: RegExMatch in found:
			var before := _seen.size()
			var bytes := _size(script.get(m.get_string(1)), 0)
			var objects := _seen.size() - before
			if objects > 300:
				print("STATIC %8d objects  %s.%s" % [objects, path.get_file(), m.get_string(1)])
			total += bytes
			rows.append([bytes, "%s.%s" % [path.get_file(), m.get_string(1)]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("STATIC %s: %d MB in %d variables" % [label, total / 1048576, rows.size()])
	for r: Array in rows.slice(0, 25):
		print("STATIC %8.1f MB  %s" % [r[0] / 1048576.0, r[1]])
	_seen.clear()
	_print_orphans()
	_print_listeners()


## Who listens to what outlives the scenes: a connection keeps the listener alive.
static func _print_listeners() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var long_lived: Array[Object] = [tree, tree.root, RenderingServer, Input, DisplayServer]
	long_lived.append_array(tree.root.get_children())
	for o: Object in long_lived:
		for sig: Dictionary in o.get_signal_list():
			var n := o.get_signal_connection_list(str(sig["name"])).size()
			if n > 3:
				print("STATIC %6d listeners  %s.%s" % [n, o, sig["name"]])


## Nodes outside the scene tree by script or class: nobody frees them with the scene.
static func _print_orphans() -> void:
	var count := {}
	for id: int in Node.get_orphan_node_ids():
		var n := instance_from_id(id) as Node
		var script := n.get_script() as Script
		var top := n
		while top.get_parent() != null:
			top = top.get_parent()
		var owner := top.get_script() as Script
		var name := (
			"%s in %s %s"
			% [
				n.get_class() if script == null else script.resource_path.get_file(),
				top.name,
				"" if owner == null else owner.resource_path.get_file(),
			]
		)
		count[name] = int(count.get(name, 0)) + 1
	var names := count.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return count[a] > count[b])
	print("STATIC orphans: %d" % Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for name: String in names.slice(0, 25):
		print("STATIC %6d x  %s" % [count[name], name])


static func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	return out


static func _size(v: Variant, depth: int) -> int:
	if depth > DEEP:
		return 0
	if typeof(v) == TYPE_ARRAY:
		var n := 24 * (v as Array).size()
		for e: Variant in v:
			n += _size(e, depth + 1)
		return n
	if typeof(v) == TYPE_DICTIONARY:
		var n := 80 * (v as Dictionary).size()
		for key: Variant in v:
			n += _size(key, depth + 1) + _size(v[key], depth + 1)
		return n
	if typeof(v) == TYPE_OBJECT:
		return 0 if not is_instance_valid(v) else _size_of_object(v as Object, depth)
	if typeof(v) >= TYPE_PACKED_BYTE_ARRAY or typeof(v) == TYPE_STRING:
		return var_to_bytes(v).size()
	return 0


static func _size_of_object(o: Object, depth: int) -> int:
	if o is Node or o is Script or _seen.has(o.get_instance_id()):
		return 0
	_seen[o.get_instance_id()] = true
	if o is Mesh:
		return Census.size_of(o as Mesh)
	if o is ImageTexture:
		var image := (o as ImageTexture).get_image()
		return 0 if image == null else image.get_data_size()
	if o is Image:
		return (o as Image).get_data_size()
	var n := 0
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & (PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_STORAGE):
			n += _size(o.get(str(p["name"])), depth + 1)
	return n
