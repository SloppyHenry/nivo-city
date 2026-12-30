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
	_hidden[p] = _shrink(p, [])
	var key := "%s/%s" % [p.group, p.model]
	if BuildingAssets.exists(key):
		HouseOccluder.open(p, p.transform * BuildingAssets.aabb(key))


## Hides [p] also in stages of its stack that were built after [method hide].
func extend(p: GlbPlacement) -> void:
	var rec: Array = _hidden.get(p, [])
	rec.append_array(_shrink(p, rec.map(func(r: Array) -> MultiMesh: return r[0])))


## Shrinks [p] in all stages but [param done]; returns what [method show] needs.
func _shrink(p: GlbPlacement, done: Array) -> Array:
	var rec: Array = []
	for mm: MultiMesh in _multimeshes(p):
		if done.has(mm):
			continue
		for i: int in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			if xf.origin.distance_to(p.transform.origin) < 0.05:
				rec.append([mm, i, xf])
				mm.set_instance_transform(
					i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf.origin)
				)
	return rec


## Hides [p] again after its stack was rebuilt (old references are invalid).
func rebind(p: GlbPlacement) -> void:
	if _hidden.has(p):
		_hidden.erase(p)
		hide(p)


func show(p: GlbPlacement) -> void:
	HouseOccluder.close(p)
	for r: Array in _hidden.get(p, []):
		(r[0] as MultiMesh).set_instance_transform(int(r[1]), r[2])
	_hidden.erase(p)


## The MultiMeshes (all stages and the shadow copy) of the stack that contains [p].
func _multimeshes(p: GlbPlacement) -> Array[MultiMesh]:
	var out: Array[MultiMesh] = []
	var batch := BuildingBatch.batch_key(p, CityBuildings.CELL)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	for name: String in BuildingBatch.names(label):
		var inst := _city.get_node_or_null(name) as MultiMeshInstance3D
		if inst != null:
			out.append(inst.multimesh)
	return out
