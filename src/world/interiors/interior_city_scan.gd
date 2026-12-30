class_name InteriorCityScan
extends RefCounted
## Finds the enterable buildings of the city: the MultiMesh stacks per model and
## cell, plus the islands (scenes of their own) from the city's placements. Every
## stack is only read once.

var _scanned: Dictionary = {}


## Calls [found] (model key, transform, buildings) for every building not seen yet.
func run(buildings: Node, catalog: InteriorCatalog, found: Callable) -> void:
	var prefixes := {}
	for key: String in catalog.keys():
		prefixes[key.replace("/", "_")] = key
	# Near stages exist only around the camera, far ones for every stack.
	var city := buildings as CityBuildings
	var suffix := BuildingBatch.FERN if city != null and city.stages != null else ""
	for child: Node in buildings.get_children():
		var id := child.get_instance_id()
		if _scanned.has(id):
			continue
		_scanned[id] = true
		var mmi := child as MultiMeshInstance3D
		if mmi != null:
			_stack(mmi, suffix, prefixes, buildings, found)
	if city == null:
		return
	for p: GlbPlacement in city.placements:
		if p.group == IslandPlanner.GROUP:
			found.call(p.group + "/" + p.model, p.transform, buildings)


## Stack names are "group_model_cx_cz"; other parts carry a suffix; the
## stacks whose names end with [param suffix] are read.
func _stack(
	mmi: MultiMeshInstance3D, suffix: String, prefixes: Dictionary, buildings: Node, found: Callable
) -> void:
	if not String(mmi.name).ends_with(suffix):
		return
	var parts := String(mmi.name).trim_suffix(suffix).split("_")
	var key: String = prefixes.get("_".join(parts.slice(0, -2)), "")
	if key.is_empty():
		return
	for i: int in mmi.multimesh.instance_count:
		var xf := mmi.multimesh.get_instance_transform(i)
		if xf.origin.y > InteriorCityShell.AWAY.y + 1.0:
			found.call(key, xf, buildings)
