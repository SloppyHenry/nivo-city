class_name BuildRelease
extends RefCounted
## The helpers of the build mode are reference counted and know each other in circles (roads,
## houses, terrain, input …). Without this they outlive the scene together with the whole street
## plan and every house: 50 MB more after each visit to a city.

const FOLDER := "res://src/build/"


## Ends the running work of [param helpers].
static func stop(helpers: Array) -> void:
	for helper: Object in helpers:
		helper.call(&"shutdown")


## Cuts what the helpers in [param roots] and everything they reach hold of each other. Only for
## the end of the build mode: none of them works afterwards.
static func cut(roots: Array) -> void:
	var seen := {}
	var stack: Array[RefCounted] = []
	stack.assign(roots)
	while not stack.is_empty():
		var helper: RefCounted = stack.pop_back()
		if seen.has(helper):
			continue
		seen[helper] = true
		_collect(helper, stack)
	for helper: RefCounted in seen:
		_cut_one(helper)


static func _collect(helper: RefCounted, stack: Array[RefCounted]) -> void:
	for name: StringName in _variables(helper, TYPE_OBJECT):
		var value: Variant = helper.get(name)
		if is_instance_valid(value) and _is_helper(value as Object):
			stack.append(value as RefCounted)


static func _cut_one(helper: RefCounted) -> void:
	for sig: Dictionary in helper.get_signal_list():
		for c: Dictionary in helper.get_signal_connection_list(str(sig["name"])):
			(c["signal"] as Signal).disconnect(c["callable"] as Callable)
	for name: StringName in _variables(helper, TYPE_CALLABLE):
		helper.set(name, Callable())
	for name: StringName in _variables(helper, TYPE_OBJECT):
		helper.set(name, null)


static func _variables(helper: RefCounted, type: Variant.Type) -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Dictionary in helper.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and int(p["type"]) == type:
			out.append(StringName(str(p["name"])))
	return out


## Data that others share (map, street plan, terrain) lives in other folders and stays whole.
static func _is_helper(o: Object) -> bool:
	if not o is RefCounted or o is Resource:
		return false
	var script := o.get_script() as Script
	return script != null and script.resource_path.begins_with(FOLDER)
