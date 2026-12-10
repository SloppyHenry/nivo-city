class_name BuildingHider
extends RefCounted
## Hides and shows houses and small stuff in the scene without rebuilding the MultiMeshes:
## the instance gets a vanishingly small scale. Same stack naming
## as in [CityBuildings] (model and cell).

var _city: CityBuildings
## GlbPlacement → list of [MultiMesh, instance, original transform].
var _hidden := {}


func setup(city: CityBuildings) -> void:
	_city = city


func is_hidden(p: GlbPlacement) -> bool:
	return _hidden.has(p)


func hidden_list() -> Array:
	return _hidden.keys()


## Hides [p] (all stages: near and far).
func hide(p: GlbPlacement) -> void:
	if _hidden.has(p):
		return
	var rec: Array = []
	for mm: MultiMesh in _multimeshes(p):
		for i: int in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			if xf.origin.distance_to(p.transform.origin) < 0.05:
				rec.append([mm, i, xf])
				mm.set_instance_transform(
					i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf.origin)
				)
	_hidden[p] = rec


## Hides [p] again after its stack was rebuilt (old references are invalid).
func rebind(p: GlbPlacement) -> void:
	if _hidden.has(p):
		_hidden.erase(p)
		hide(p)


func show(p: GlbPlacement) -> void:
	for r: Array in _hidden.get(p, []):
		(r[0] as MultiMesh).set_instance_transform(int(r[1]), r[2])
	_hidden.erase(p)


## The MultiMeshes (all stages and the shadow copy) of the stack that contains [p].
func _multimeshes(p: GlbPlacement) -> Array[MultiMesh]:
	var out: Array[MultiMesh] = []
	var c := Vector2i(
		floori(p.transform.origin.x / CityBuildings.CELL),
		floori(p.transform.origin.z / CityBuildings.CELL)
	)
	var batch := "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	for name: String in BuildingBatch.names(label):
		var inst := _city.get_node_or_null(name) as MultiMeshInstance3D
		if inst != null:
			out.append(inst.multimesh)
	return out
