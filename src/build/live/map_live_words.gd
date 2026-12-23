class_name MapLiveWords
extends RefCounted
## German words for the tools of the map server (`native/map_mcp`) in the panel
## "Was die KI gerade tut".

const TOOLS := {
	"map_open": "Karte ansehen",
	"map_overview": "Karte ansehen",
	"map_region": "Umgebung ansehen",
	"map_preview": "Kartenbild ansehen",
	"map_check": "Karte prüfen",
	"street_network": "Straßennetz ansehen",
	"terrain_profile": "Gelände ansehen",
	"map_save": "Karte speichern",
	"map_undo": "Schritt zurück",
	"map_options": "Kartenoptionen",
	"terrain_generate": "Gelände erzeugen",
	"terrain_brush": "Gelände formen",
	"water_sea": "Meer anlegen",
	"water_river": "Fluss anlegen",
	"water_lake": "See anlegen",
	"water_remove": "Wasser entfernen",
	"shore_wall": "Ufermauer bauen",
	"harbour_basin": "Hafenbecken bauen",
	"dam": "Staumauer bauen",
	"waterfall": "Wasserfall bauen",
	"street_add": "Straße bauen",
	"street_grid": "Straßenraster bauen",
	"street_remove": "Straße abreißen",
	"street_change": "Straße ändern",
	"street_node_move": "Kreuzung verschieben",
	"roundabout_add": "Kreisverkehr bauen",
	"roundabout_remove": "Kreisverkehr entfernen",
	"houses_place": "Häuser setzen",
	"houses_along_street": "Häuser an die Straße setzen",
	"zone_fill": "Bezirk bebauen",
	"plants_place": "Pflanzen setzen",
	"plants_scatter": "Pflanzen streuen",
	"plants_grow": "Bewuchs wachsen lassen",
	"green_area_add": "Grünfläche anlegen",
	"furniture_place": "Straßenmöbel setzen",
	"furniture_along_street": "Straßenmöbel aufreihen",
	"items_change": "Gebautes ändern",
	"items_remove": "Gebautes entfernen",
	"stop_add": "Haltepunkt setzen",
	"player_start_set": "Spielerstart setzen",
	"player_start_choose": "Spielerstart wählen",
	"zone_add": "Bezirk festlegen",
	"place_add": "Ort setzen",
	"party_ship_moor": "Partyschiff anlegen",
}


static func of(tool: String) -> String:
	return str(TOOLS.get(tool, "Kartenarbeit"))
