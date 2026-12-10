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
	for child: Node in buildings.get_children():
		var id := child.get_instance_id()
		if _scanned.has(id):
			continue
		_scanned[id] = true
		var mmi := child as MultiMeshInstance3D
		if mmi != null:
			_stack(mmi, prefixes, buildings, found)
	var city := buildings as CityBuildings
	if city == null:
		return
	for p: GlbPlacement in city.placements:
		if p.group == IslandPlanner.GROUP:
			found.call(p.group + "/" + p.model, p.transform, buildings)


## Stack names are "group_model_cx_cz"; far and shadow stacks carry a suffix.
func _stack(
	mmi: MultiMeshInstance3D, prefixes: Dictionary, buildings: Node, found: Callable
) -> void:
	var parts := String(mmi.name).split("_")
	var key: String = prefixes.get("_".join(parts.slice(0, -2)), "")
	if key.is_empty():
		return
	for i: int in mmi.multimesh.instance_count:
		var xf := mmi.multimesh.get_instance_transform(i)
		if xf.origin.y > InteriorCityShell.AWAY.y + 1.0:
			found.call(key, xf, buildings)
