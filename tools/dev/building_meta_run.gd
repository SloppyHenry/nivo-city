extends RefCounted
## Collects [BuildingMeta] records of all model GLBs (started by building_meta.gd).


## Writes the file; returns the number of models (0 on error).
func write() -> int:
	var models := {}
	var done := 0
	for key: String in keys():
		models[key] = record(key)
		done += 1
		if done % 40 == 0:
			BuildingAssets.clear_cache()  # meshes of hundreds of models would fill the memory
	return models.size() if BuildingMeta.write(models) else 0


## Record of [param key] read from its GLB.
static func record(key: String) -> Dictionary:
	return BuildingMeta.encode(
		BuildingAssets.aabb(key),
		BuildingAssets.footprint(key),
		BuildingAssets.anchor(key),
		BuildingAssets.entrances(key),
		GraphSignPlanner.has_lettering(key)
	)


## "group/model" of every GLB under assets/models, without the figure folders.
static func keys() -> Array[String]:
	var out: Array[String] = []
	for group: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		if BuildingAssets.is_figure_group(group):
			continue
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + group):
			if f.ends_with(".glb"):
				out.append(group + "/" + f.get_basename())
	out.sort()
	return out
