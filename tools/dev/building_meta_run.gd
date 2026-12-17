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
		has_lettering(key)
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


## True if the GLB brings its own signs: a lettering node ("_schrift", "_schrift_de",
## extras teil "schrift"), a "schild" node or a light role "neon_schrift". Reads only the
## glTF JSON chunk. Stored as "schrift" in [BuildingMeta].
static func has_lettering(key: String) -> bool:
	var f := FileAccess.open(BuildingAssets.path(key), FileAccess.READ)
	if f == null or f.get_length() <= 20:
		return BuildingMeta.lettering(key)
	f.seek(12)
	var n := f.get_32()
	f.seek(20)
	var parsed: Variant = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
	if not parsed is Dictionary:
		return false
	var re := RegEx.create_from_string("_schrift(_|$)|schild")
	for node: Variant in (parsed as Dictionary).get("nodes", []):
		var d := node as Dictionary
		var extras: Dictionary = d.get("extras", {}) if d.get("extras") is Dictionary else {}
		if re.search(str(d.get("name", ""))) != null or str(extras.get("teil", "")) == "schrift":
			return true
		var roles: Variant = JSON.parse_string(str(extras.get("lichtrollen", "{}")))
		if roles is Dictionary and (roles as Dictionary).values().has("neon_schrift"):
			return true
	return false
