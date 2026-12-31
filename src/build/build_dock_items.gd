class_name BuildDockItems
extends RefCounted
## Catalog entries and pictures of the map editor's context bar ([BuildContextBar]).

## Card keys of the green tool's mixes: this prefix and the preset name.
const MIX := "mix:"
const MIX_LABELS := {"park": "Park", "wald": "Wald", "wiese": "Wiese"}


## Entries {name, key, kind, tool, tex | tex_path} of a catalog tool; "words" is found by the
## search as well.
static func items_for(cid: StringName) -> Array:
	var out: Array = []
	match cid:
		&"house":
			for e: Array in CatalogThumbs.all_buildings():
				out.append(_thumb_entry(e))
		&"green":
			out = green_items(true, true)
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


## Cards of the green tool: the mixes (picture put together from their plants) and every
## model of [GreeneryCatalog] with its rendered preview, sorted by its categories. Trees and video
## boards have one card per form ([ModelForms]), in the version [param chosen] (form -> key,
## see [TreeStyleRow]).
static func green_items(mixes: bool, models: bool, chosen: Dictionary = {}) -> Array:
	var out: Array = []
	for preset: String in MIX_LABELS if mixes else {}:
		var keys: Array = (GreeneryGenerator.PRESETS[preset]["mix"] as Dictionary).keys()
		out.append(
			{
				"name": MIX_LABELS[preset],
				"key": MIX + preset,
				"kind": "Mischungen",
				"tex": CatalogThumbs.mix(preset, keys)
			}
		)
	var tabs := GreeneryCatalog.tabs() if models else {}
	for tab: String in tabs:
		for key: String in tabs[tab]:
			var form := ModelForms.form_of(key)
			if not form.is_empty() and key != str(chosen.get(form, ModelForms.first_of(form))):
				continue
			var plain := key.trim_suffix("_s0") if form.is_empty() else form
			var long := _umlauts(GreeneryCatalog.label_of(plain))
			var short := ModelForms.name_of(form)
			out.append(
				{
					"name": long if short.is_empty() else short,
					"words": long,
					"key": key,
					"kind": tab,
					"tex_path": CatalogThumbs.greenery_path(key)
				}
			)
	return out


## Thumbnail entry [label, group, key, path]; the kind is the readable group.
static func _thumb_entry(e: Array) -> Dictionary:
	var key := str(e[2])
	var shop := HouseKind.shop_of_model(key, {})
	var business: Dictionary = HouseKind.businesses().get(shop.get("geschaeft", ""), {})
	return {
		# A shop is found by what it sells; its model name counts for the search.
		"name": str(business.get("de", e[0])),
		"words": str(e[0]),
		"house": HouseKind.of(key),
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
