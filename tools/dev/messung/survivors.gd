@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_cast")
extends RefCounted
## Finds what outlives a scene: [method remember] walks everything reachable from a node and notes
## how it was reached, [method print_all] lists by script or class what is still alive later.

## id of the object -> [name of its script or class, how it was reached]
static var _known := {}


static func remember(root: Node) -> void:
	_known.clear()
	var stack: Array = [[root, "root", 0]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		_visit(top[0], top[1], top[2], stack)
	print("ALIVE noted %d objects" % _known.size())


static func print_all() -> void:
	var count := {}
	var way := {}
	for id: int in _known:
		if not is_instance_id_valid(id):
			continue
		var name: String = _known[id][0]
		count[name] = int(count.get(name, 0)) + 1
		way[name] = _known[id][1]
	var names := count.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return count[a] > count[b])
	for name: String in names.slice(0, 40):
		print("ALIVE %6d x  %s  via %s" % [count[name], name, str(way[name]).right(110)])


static func _visit(v: Variant, way: String, depth: int, stack: Array) -> void:
	if depth > 60:
		return
	match typeof(v):
		TYPE_ARRAY:
			for e: Variant in v:
				if typeof(e) in [TYPE_ARRAY, TYPE_DICTIONARY, TYPE_OBJECT]:
					stack.append([e, way + "[]", depth + 1])
		TYPE_DICTIONARY:
			for key: Variant in v:
				for e: Variant in [key, v[key]]:
					if typeof(e) in [TYPE_ARRAY, TYPE_DICTIONARY, TYPE_OBJECT]:
						stack.append([e, way + "{}", depth + 1])
		TYPE_OBJECT:
			if is_instance_valid(v) and not _known.has(v.get_instance_id()):
				_note(v as Object, way, depth, stack)


static func _note(o: Object, way: String, depth: int, stack: Array) -> void:
	var script := o.get_script() as Script
	var name := o.get_class()
	if script != null:
		name = script.resource_path.get_file()
		if name.is_empty():
			name = (
				"inner class with "
				+ str(
					script.get_script_property_list().slice(1, 4).map(
						func(p: Dictionary) -> String: return str(p["name"])
					)
				)
			)
	_known[o.get_instance_id()] = [name, way]
	if o is Script or o is Mesh or o is Texture:
		return
	if o is Node:
		for c: Node in (o as Node).get_children(true):
			stack.append([c, way + "/" + str(c.name), depth + 1])
	for p: Dictionary in o.get_property_list():
		if int(p["type"]) in [TYPE_ARRAY, TYPE_DICTIONARY, TYPE_OBJECT, TYPE_NIL]:
			if int(p["usage"]) & (PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_STORAGE):
				stack.append([o.get(str(p["name"])), way + "." + str(p["name"]), depth + 1])
