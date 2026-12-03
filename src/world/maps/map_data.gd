class_name MapData
extends RefCounted
## Karte im Kartenformat v1 (`docs/technik/KARTENFORMAT.md`): reine Daten, kein Code.
## Inhalt ist JSON-tauglich (Zahlen, Texte, Listen); [MapCodec] wandelt von/nach
## `karte.json`, [MapValidator] prüft fremde Dateien, [MapStore] liest/schreibt.

## Aktuelle Formatversion; neuere Dateien werden abgelehnt.
const VERSION := 2
## Dateiname der Karte im Kartenordner.
const FILE := "karte.json"
## Höchstgröße einer `karte.json` in Bytes (Schutz vor Riesendateien).
const MAX_BYTES := 16 * 1024 * 1024
## Weltgrenze: alle Koordinaten liegen in ±[LIMIT] Metern.
const LIMIT := 20000.0

## Formatversion der geladenen Datei.
var version: int = VERSION
## Anzeigename der Karte.
var map_name: String = ""
## Ausdehnung der Karte in Metern (Breite x, Tiefe z).
var size: Vector2 = Vector2.ZERO
## Bebauter Bereich als Rechteck (x0, z0, x1, z1) in der xz-Ebene.
var bounds: Rect2 = Rect2()
## Halbe Kantenlänge des Kerns (Plan-Meta `half_extent`).
var half_extent: float = 0.0
## Knoten: {id, x, z, y}. Enden der Segmente.
var nodes: Array[Dictionary] = []
## Segmente: {id, a, b, class, kind, name, points} (points = innere Punkte [x, z, y]).
## kind: strasse, parkweg, gleis, bruecke.
var segments: Array[Dictionary] = []
## Gebiete: {name, rect [x0, z0, x1, z1], polygon [[x, z] ...]}.
var areas: Array[Dictionary] = []
## Kanalband (x0, z0, x1, z1); leer = keins.
var canal: Array[float] = []
## Plätze: {name, x, z, kind, radius, rx, ry, angle_deg}.
var plazas: Array[Dictionary] = []
## Tore nach außen: {name, x, z}.
var gates: Array[Dictionary] = []
## Wendehammer: {x, z, radius}.
var cul_de_sacs: Array[Dictionary] = []
## Gesetzte Gebäude: {key, x, z, rot}.
var buildings_placed: Array[Dictionary] = []
## Entfernte Generator-Gebäude: {x, z}.
var buildings_removed: Array[Dictionary] = []
## Startwert der Gebäudeplanung.
var building_seed: int = 0
## Grünflächen (Pinsel/Polygone) und Einzelobjekte, Aufbau wie `GreeneryData`.
var greenery_areas: Array[Dictionary] = []
var greenery_objects: Array[Dictionary] = []
## Props: {typ, x, z, rot, text?}.
var props: Array[Dictionary] = []
## Viertel (gemalt, später); freie Einträge {name, ...}.
var districts: Array[Dictionary] = []
## Spielerstart {x, z, rot}.
var player_start: Dictionary = {"x": 0.0, "z": 0.0, "rot": 0.0}
## Startwert der Karte (Zufall für Verkehr, Bürger, Asphalt).
var start_seed: int = 0
## Steigungsgrenzen je Klasse (leer = Standard D9).
var max_grade: Array[float] = []
## Gelände (Format v2): Wörterbuch von [TerrainCodec]; leer = flach (Version 1).
var terrain: Dictionary = {}
## Dateien neben `karte.json`, die später dazukommen (Höhe, Viertel, Vorschau).
const EXTRA_FILES: Array[String] = ["hoehe.png", "viertel.png", "vorschau.png"]
