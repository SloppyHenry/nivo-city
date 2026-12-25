class_name MapWords
extends RefCounted
## Words of the city map in German and English (by locale like [UiFormat]).

const WORDS := {
	"karte": ["Karte", "Map"],
	"metro": ["U-Bahn", "Subway"],
	"laden": ["Läden", "Shops"],
	"nacht": ["Bars und Clubs", "Bars and clubs"],
	"saeule": ["Ladesäulen", "Chargers"],
	"taxi": ["Taxistände", "Taxi stands"],
	"bus": ["Bushaltestellen", "Bus stops"],
	"boot": ["Liegeplätze", "Boat berths"],
	"parken": ["Parkplätze", "Parking"],
	"tanken": ["Tankstellen", "Petrol stations"],
	"aussicht": ["Aussichtspunkte", "Viewpoints"],
	"automat": ["Automaten", "Vending machines"],
	"ziel": ["Ziel", "Goal"],
	"auto": ["Auto", "Car"],
	"herholen": ["Auto holen", "Fetch car"],
	"zuhause": ["Zuhause", "Home"],
	"laden_taste": ["Laden", "Charge"],
	"weg": ["Weg", "Clear"],
	"klick": ["Klick", "Click"],
	"entf": ["Entf", "Del"],
	"rad": ["Rad", "Wheel"],
	"zoom": ["Zoom", "Zoom"],
	"zu_mir": ["Zu mir", "To me"],
	"zu": ["Zu", "Close"],
	"filter": ["Filter", "Filter"],
	"filtern": ["1–9: ein- und ausblenden", "1–9: show and hide"],
	"schieben": ["Karte", "Map"],
	"kein_ziel": ["Kein Ziel", "No goal"],
	"klick_ziel": ["Klick auf die Karte setzt eins", "Click the map to set one"],
	"kreuz_ziel": ["L3 setzt eins im Kreuz", "L3 sets one at the cross"],
	"kartenpunkt": ["Kartenpunkt", "Map point"],
	"mein_auto": ["Mein Auto", "My car"],
	"taxi_titel": ["Wohin?", "Where to?"],
	"taxi_wahl": ["Ziel auf der Karte wählen", "Pick a goal on the map"],
	"preis": ["Preis wird angefragt …", "Asking for the price …"],
	"los": ["Nochmal klicken: los", "Click again to go"],
	"los_pad": ["Nochmal bestätigen: los", "Confirm again to go"],
	"losfahren": ["Los", "Go"],
	"navi_ziel": ["Navi-Ziel", "Route goal"],
	"zurueck": ["Zurück", "Back"],
	"bar": ["Bar", "Bar"],
	"club": ["Club", "Club"],
	"orte": ["Orte", "Places"],
	"naeher": ["Klick: näher heran", "Click: zoom in"],
	"entfernt": ["entfernt", "away"],
}


static func english() -> bool:
	return TranslationServer.get_locale().to_lower().begins_with("en")


## The word [param id] in the language of the interface; [param id] itself if unknown.
static func of(id: String) -> String:
	var pair: Array = WORDS.get(id, [id, id])
	return pair[1] if english() else pair[0]


## Distance as "120 m" or "1,8 km" ("1.8 km" in English).
static func distance(m: float) -> String:
	if m < 1000.0:
		return "%d m" % (roundi(m / 10.0) * 10)
	var km := String.num(m / 1000.0, 1)
	return "%s km" % (km if english() else km.replace(".", ","))
