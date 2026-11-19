class_name CityModelLists
extends RefCounted
## Welche GLB-Modelle ("gruppe/modell") in welches Stadtgebiet kommen
## ([BlockBuildingPlanner]). Reine Daten; neue Lieferungen hier eintragen.

## Slums (B49-B51): Hütten, Container-Wohnungen, Buden.
const SLUM_MODELS: Array = [
	"slums/huette_klein",
	"slums/huette_anbau",
	"slums/huette_zwei",
	"slums/huette_laden",
	"slums/container_2",
	"slums/container_3",
	"slums/container_4",
	"slums/garkueche",
	"slums/marktstand",
	"slums/budenzeile",
]
## Plattenbauten (Karte: Südstadt).
const HOUSING_MODELS: Array = [
	"hochhaeuser/mt_wohn",
	"hochhaeuser/wohnturm",
	"hochhaeuser/mt_loft",
	"haeuser/stadthaus_wohnen",
	"stadtbauten/supermarkt",
]
## Industrie (Hallen + B52/B53). Großbauten zusätzlich als Anker in [CityQuarters].
const INDUSTRY_MODELS: Array = [
	"stadtbauten/lagerhalle",
	"stadtbauten/halle_kuehl",
	"stadtbauten/halle_werkstatt",
	"industrie/lkw_umschlag",
	"industrie/containerstapel",
	"industrie/schrottplatz",
	"industrie/tanklager",
	"industrie/chemiewerk",
	"industrie/giesserei",
]
const DOCK_MODELS: Array = [
	"stadtbauten/lagerhalle",
	"stadtbauten/halle_kuehl",
	"industrie/containerstapel",
	"industrie/portalkran",
	"industrie/lkw_umschlag",
]
const SLUM_INNER: Array = ["slums/huette_klein", "slums/container_2", "slums/marktstand"]

## Modelle je Gebiet, reihum an die Blockkanten; Gebiete ohne Eintrag bleiben leer.
## Große Einzelbauten und Eckbauten kommen über [CityQuarters] (Anker, Ecken).
const AREA_MODELS: Dictionary = {
	"TÜRMEVIERTEL":
	[
		"hochhaeuser/artdeco",
		"hochhaeuser/buero_glas",
		"hochhaeuser/hotel_neon",
		"hochhaeuser/podium",
		"hochhaeuser/schlank",
		"hochhaeuser/versetzt",
		"hochhaeuser/wohnturm",
		"stadtbauten/kaufhaus",
		"hochhaeuser/mt_eck",
		"hochhaeuser/mt_scheibe",
		"hochhaeuser/mt_kasten",
		"hochhaeuser/mt_stufe",
		"hochhaeuser/mt_wohn",
		"hochhaeuser/mt_schmal",
		"hochhaeuser/mt_loft",
		"hochhaeuser/mt_nadel",
	],
	"KULTURMEILE":
	[
		"stadtbauten/kino",
		"stadtbauten/gruenderzeit",
		"stadtbauten/diner",
		"stadtbauten/buero_mittel",
		"kulturmeile/galerie",
		"kulturmeile/cafe",
		"kulturmeile/plattenladen",
		"kulturmeile/jazzclub",
		"kulturmeile/kunstschule",
	],
	"ALTSTADT":
	[
		"haeuser/stadthaus_laden",
		"haeuser/stadthaus_wohnen",
		"stadtbauten/gruenderzeit",
		"altstadt/haus_schmal",
		"altstadt/haus_baecker",
		"altstadt/haus_bar",
		"altstadt/haus_buch",
		"altstadt/haus_erker",
		"altstadt/haus_fachwerk",
		"altstadt/haus_hoch",
		"altstadt/haus_mansard",
		"altstadt/haus_durchfahrt",
	],
	"INDUSTRIE": INDUSTRY_MODELS,
	"WOHNBLOCKS": HOUSING_MODELS,
	"SLUMS": SLUM_MODELS,
	# Gegenden außerhalb des Quadrats (Umriss aus der Weltkarte)
	"INDUSTRIE_OST": INDUSTRY_MODELS,
	"VELAHAFEN": DOCK_MODELS,
	"BLECHVIERTEL": SLUM_MODELS,
	"BRUECKENVIERTEL": SLUM_MODELS,
	"SUEDSTADT": HOUSING_MODELS,
	"BAHNHOFSVIERTEL":
	[
		"hochhaeuser/hotel_neon",
		"stadtbauten/buero_mittel",
		"stadtbauten/kaufhaus",
		"stadtbauten/diner",
		"haeuser/stadthaus_laden",
		"stadtbauten/parkhaus",
		"bahnhofsviertel/hotel_komet",
		"bahnhofsviertel/hotel_luna",
		"bahnhofsviertel/hotel_orbit",
		"bahnhofsviertel/pfandhaus",
		"bahnhofsviertel/imbiss_zeile",
		"hochhaeuser/mt_wohn",
		"hochhaeuser/mt_loft",
	],
}
## Blockinneres (Innenringe großer Blöcke, B32); fehlt ein Gebiet: [constant AREA_MODELS].
const INNER_MODELS: Dictionary = {
	"INDUSTRIE":
	[
		"hinterhoefe/werkhof",
		"hinterhoefe/hinterhaus",
		"hinterhoefe/garage_box",
		"hinterhoefe/hof",
	],
	"SLUMS": SLUM_INNER,
	"BLECHVIERTEL": SLUM_INNER,
	"BRUECKENVIERTEL": SLUM_INNER,
	"WOHNBLOCKS": ["hinterhoefe/hof", "hinterhoefe/garage_box"],
	"SUEDSTADT": ["hinterhoefe/hof", "hinterhoefe/garage_box"],
	"INDUSTRIE_OST": ["hinterhoefe/werkhof", "industrie/containerstapel", "hinterhoefe/garage_box"],
	"VELAHAFEN": ["industrie/containerstapel", "hinterhoefe/werkhof"],
	"BAHNHOFSVIERTEL": ["hinterhoefe/hinterhaus", "hinterhoefe/garage_box", "hinterhoefe/hof"],
	"KULTURMEILE": ["hinterhoefe/hinterhaus", "hinterhoefe/hof", "hinterhoefe/garage_box"],
	"ALTSTADT": ["hinterhoefe/hinterhaus", "hinterhoefe/hof", "hinterhoefe/garage_box"],
}
## Wahrzeichen und öffentliche Gebäude je Gebiet, je eines (zuerst im größten
## Block, der passt). Oper und Rathaus stehen im Kulturforum (Großblock an der
## Kulturmeile, Mitte im Türmeviertel-Rechteck).
const LANDMARKS: Dictionary = {
	"KULTURMEILE": ["wahrzeichen/museum", "wahrzeichen/konzerthaus", "wahrzeichen/bibliothek"],
	"TÜRMEVIERTEL": ["wahrzeichen/oper", "wahrzeichen/rathaus", "oeffentlich/krankenhaus"],
	"ALTSTADT": ["oeffentlich/kirche", "oeffentlich/schule"],
	"BAHNHOFSVIERTEL": ["oeffentlich/polizei", "oeffentlich/post"],
	"INDUSTRIE": ["oeffentlich/feuerwache"],
}
## Wahrzeichen an festen Stellen außerhalb von Blöcken: Mitte (xz), Blickrichtung
## der Front, Gebiet, Anzahl, Versatz je weiterem Stück. Der Hauptbahnhof steht
## am Gleisvorfeld südlich des Bahnhofsplatzes (0, 282; Radius 18 m) und schaut
## auf den Platz; dahinter 8 Bahnsteig-Module à 20 m nach Süden (Gleise in der
## Vorlage auf `gleise_x_m` des Moduls).
const FIXED: Dictionary = {
	"wahrzeichen/hauptbahnhof":
	[Vector2(0, 330), Vector2(0, -1), "BAHNHOFSVIERTEL", 1, Vector2.ZERO],
	"wahrzeichen/bahnsteige":
	[Vector2(0, 366.5), Vector2(0, -1), "BAHNHOFSVIERTEL", 8, Vector2(0, 20)],
}
## Höchstens so oft je Block (Einzelbauten, die gereiht seltsam wirken).
const MAX_PER_BLOCK: Dictionary = {
	"slums/container_2": 1,
	"slums/container_3": 1,
	"slums/container_4": 1,
	"stadtbauten/diner": 1,
	"stadtbauten/tankstelle": 1,
	"stadtbauten/kino": 1,
	"stadtbauten/supermarkt": 2,
	"kulturmeile/theater": 1,
	"kulturmeile/oper_klein": 1,
	"kulturmeile/rathaus_klein": 1,
	"altstadt/haus_durchfahrt": 1,
	"werkviertel/silos": 1,
	"werkviertel/gasometer": 1,
	"werkviertel/schornstein": 1,
	"werkviertel/fabrik_shed": 1,
	"werkviertel/umspannwerk": 1,
	"bahnhofsviertel/motel": 1,
	"bahnhofsviertel/spielhalle": 1,
	"hinterhoefe/werkhof": 1,
	"hinterhoefe/hof": 1,
	"hinterhoefe/garage_box": 3,
	"hochhaeuser/mt_loft": 2,
	"hochhaeuser/mt_nadel": 2,
	"hochhaeuser/mt_schmal": 3,
	"industrie/tanklager": 1,
	"industrie/chemiewerk": 1,
	"industrie/giesserei": 1,
	"industrie/schrottplatz": 1,
	"industrie/portalkran": 1,
	"industrie/kuehlturm": 1,
	"industrie/walzwerk": 1,
	"slums/garkueche": 2,
	"slums/marktstand": 2,
	"slums/budenzeile": 1,
}

## Seltene Modelle: Gewichtsfaktor beim Ziehen (Container tragen alle das
## Schild „HAFENBLICK“, P4).
const RARE: Dictionary = {
	"slums/container_2": 0.2,
	"slums/container_3": 0.2,
	"slums/container_4": 0.2,
}
## Größter Rücksprung von der Straße (m) je Gebiet: Parzellen mit
## unterschiedlichem Abstand und Vorgarten statt gerader Zeilen (P4).
const SETBACK: Dictionary = {
	"SLUMS": 3.0,
	"BLECHVIERTEL": 3.0,
	"BRUECKENVIERTEL": 3.0,
	"WOHNBLOCKS": 4.0,
	"SUEDSTADT": 5.0,
}
