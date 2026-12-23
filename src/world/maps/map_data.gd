class_name MapData
extends RefCounted
## Map in map format v3 (`docs/tech/MAP_FORMAT.md`): pure data, no code.
## Content is JSON-safe (numbers, strings, lists); [MapCodec] converts to/from
## `karte.json`, [MapValidator] checks foreign files, [MapStore] reads/writes.

## Current format version; newer files are rejected (features: [MapFeatures]).
const VERSION := 3
## File name of the map in the map folder.
const FILE := "karte.json"
## Maximum size of a `karte.json` in bytes (guard against huge files).
const MAX_BYTES := 16 * 1024 * 1024
## World limit: all coordinates lie within ±[LIMIT] meters.
const LIMIT := 20000.0

## Format version of the loaded file.
var version: int = VERSION
## Features the file lists in `braucht` (format v3, [MapFeatures]).
var needs: Array[String] = []
## Display name of the map.
var map_name: String = ""
## Size of the map in meters (width x, depth z).
var size: Vector2 = Vector2.ZERO
## Built-up area as a rectangle (x0, z0, x1, z1) in the xz plane.
var bounds: Rect2 = Rect2()
## Half edge length of the core (plan meta `half_extent`).
var half_extent: float = 0.0
## Nodes: {id, x, z, y}. Ends of the segments.
var nodes: Array[Dictionary] = []
## Segmente: {id, a, b, class, kind, name, points} (points = innere Punkte [x, z, y]).
## kind: strasse, parkweg, gleis, bruecke.
var segments: Array[Dictionary] = []
## Gebiete: {name, rect [x0, z0, x1, z1], polygon [[x, z] ...]}.
var areas: Array[Dictionary] = []
## Kanalband (x0, z0, x1, z1); leer = keins.
var canal: Array[float] = []
## Squares: {name, x, z, kind, radius, rx, ry, angle_deg}.
var plazas: Array[Dictionary] = []
## Gates to the outside: {name, x, z}.
var gates: Array[Dictionary] = []
## Wendehammer: {x, z, radius}.
var cul_de_sacs: Array[Dictionary] = []
## Placed buildings: {key, x, z, rot}.
var buildings_placed: Array[Dictionary] = []
## Removed generator buildings: {x, z}.
var buildings_removed: Array[Dictionary] = []
## Seed of the building planning.
var building_seed: int = 0
## Green areas (brush/polygons) and single objects, structure like `GreeneryData`.
var greenery_areas: Array[Dictionary] = []
var greenery_objects: Array[Dictionary] = []
## Props: {typ, x, z, rot, text?}.
var props: Array[Dictionary] = []
## Stops marked on streets: {art: "taxi" | "bus", x, z, rot}. (x, z) lies on the roadway
## line, [code]rot[/code] (degrees, yaw) is the driving direction with the stop on its right.
var stops: Array[Dictionary] = []
## Districts (painted, later); free entries {name, ...}.
var districts: Array[Dictionary] = []
## Zones as areas ([MapZones]): {name, art, stil, geschosse [min, max], dichte, punkte [[x, z] ...]}.
var zones: Array[Dictionary] = []
## Special places ([MapPlaces]): {art, name, x, z} or areas {art, name, punkte, richtung}.
var places: Array[Dictionary] = []
## Main player start {x, z, rot, gesetzt?, modus?, name?} ([MapStarts]).
var player_start: Dictionary = {"x": 0.0, "z": 0.0, "rot": 0.0}
## Further player starts {x, z, rot, modus, name?}; the main start stays [member player_start].
var starts: Array[Dictionary] = []
## Seed of the map (randomness for traffic, citizens, asphalt).
var start_seed: int = 0
## Steigungsgrenzen je Klasse (leer = Standard D9).
var max_grade: Array[float] = []
## Terrain (format v2): dictionary from [TerrainCodec]; empty = flat (version 1).
var terrain: Dictionary = {}
## Time of day and weather the map starts with ([MapEnvironment], key `umgebung`); {} = none.
var environment: Dictionary = {}
## How the world ends at the border ([MapEdge], key `rand`: {art, breite}); {} = as before.
var edge: Dictionary = {}
## Subway ([MapMetro], key `ubahn`: {linien, bahnhoefe, strecken}); {} = none.
var metro: Dictionary = {}
## Files next to `karte.json` that come later (height, districts, preview).
const EXTRA_FILES: Array[String] = ["hoehe.png", "viertel.png", "vorschau.png"]
