class_name BuildDockItems
extends RefCounted
## Catalog entries and pictures of the map editor's context bar ([BuildContextBar]).


## Entries {name, key, kind, tool, tex | tex_path} of a catalog tool.
static func items_for(cid: StringName) -> Array:
	var out: Array = []
	match cid:
		&"house":
			for e: Array in CatalogThumbs.all_buildings():
				out.append(_thumb_entry(e))
		&"green":
			for e: Array in CatalogThumbs.all_greenery():
				out.append(_thumb_entry(e))
		&"street":
			for t: Array in RoadRules.TYPES:
				var cls := str(t[0])
				out.append({"name": str(t[1]), "key": cls, "tex": CatalogThumbs.road(cls)})
		&"stop":
			for k: String in StreetStops.KINDS:
				out.append(
					{"name": str(StopTool.NAMES[k]), "key": k, "tex": CatalogThumbs.utility(k)}
				)
		&"district":
			for q: String in HouseCatalog.quarters():
				out.append(
					{
						"name": BuildingCatalog.area_label(q),
						"key": q,
						"tex": CatalogThumbs.district(q)
					}
				)
	for it: Dictionary in out:
		it["tool"] = cid
	return out


## Thumbnail entry [label, group, key, path]; the kind is the readable group.
static func _thumb_entry(e: Array) -> Dictionary:
	var key := str(e[2])
	return {
		"name": str(e[0]),
		"key": key,
		"kind": _umlauts(BuildingCatalog.display_words(key.get_slice("/", 0))),
		"tex_path": str(e[3]),
	}


## Folder names spell umlauts out ("Hochhaeuser"); the chips show them properly.
static func _umlauts(text: String) -> String:
	for pair: Array in [["ae", "ä"], ["oe", "ö"], ["ue", "ü"], ["Ae", "Ä"], ["Oe", "Ö"]]:
		text = text.replace(str(pair[0]), str(pair[1]))
	return text


## Picture of an entry (loaded on demand).
static func tex(it: Dictionary) -> Texture2D:
	if it.has("tex"):
		return it["tex"] as Texture2D
	var path := str(it.get("tex_path", ""))
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
