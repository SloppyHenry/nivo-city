class_name BuildDockItems
extends RefCounted
## Catalog entries and pictures of the map editor HUD ([BuildDock]).

## Tile id, icon, short name, description (same ids as [constant TOOLS]).
const SIDEBAR_SPECS: Array = [
	[&"select", &"cursor", "Auswählen", "Objekte in der Welt prüfen und auswählen."],
	[&"house", &"home", "Bauen", "Einzelne Gebäude gezielt platzieren."],
	[&"demolish", &"trash", "Abreißen", "Gebäude, Straßen oder Blöcke entfernen."],
	[&"street", &"road", "Straßen", "Straßennetz mit Kurven und Kreuzungen ziehen."],
	[&"terrain", &"terrain", "Gelände", "Höhe und Form ändern."],
	[&"water", &"water", "Gewässer", "Flüsse vom Hang ins Tal und Seen anlegen."],
	[&"green", &"leaf", "Grün & Deko", "Bäume, Parks und Stadtmöbel setzen."],
	[&"district", &"district", "Viertel", "Blöcke automatisch im Viertel-Stil bebauen."],
	[&"start", &"flag", "Start", "Startpunkt für den Spielmodus festlegen."],
	[&"stop", &"map", "Halte", "Taxistände und Bushaltestellen an Straßen markieren."],
]
## Catalog tabs: tool id ("" = all), icon, name.
const CATALOG_TABS: Array = [
	[&"", &"grid_all", "Alle"],
	[&"house", &"home", "Gebäude"],
	[&"street", &"road", "Straßen"],
	[&"green", &"leaf", "Grün & Deko"],
	[&"district", &"district", "Viertel"],
	[&"stop", &"map", "Haltepunkte"],
]


## Entries {name, key, tool, tex | tex_path} of a catalog tool.
static func items_for(cid: StringName) -> Array:
	var out: Array = []
	match cid:
		&"house":
			for e: Array in CatalogThumbs.all_buildings():
				out.append({"name": str(e[0]), "key": str(e[2]), "tex_path": str(e[3])})
		&"green":
			for e: Array in CatalogThumbs.all_greenery():
				out.append({"name": str(e[0]), "key": str(e[2]), "tex_path": str(e[3])})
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
				out.append({"name": q.capitalize(), "key": q, "tex": CatalogThumbs.district(q)})
	for it: Dictionary in out:
		it["tool"] = cid
	return out


## Picture of an entry (loaded on demand).
static func tex(it: Dictionary) -> Texture2D:
	if it.has("tex"):
		return it["tex"] as Texture2D
	var path := str(it.get("tex_path", ""))
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Picture of a tool for the properties card; [param items] = its catalog entries.
static func thumb(id: StringName, items: Array) -> Texture2D:
	match id:
		&"terrain":
			return CatalogThumbs.terrain(0)
		&"street":
			return CatalogThumbs.road("stadt")
		&"stop":
			return CatalogThumbs.utility("taxi")
		&"district":
			return CatalogThumbs.district("mitte")
		&"house", &"green":
			return tex(items[0] as Dictionary) if not items.is_empty() else null
		_:
			return CatalogThumbs.utility(String(id))
