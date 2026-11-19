class_name LampLayout
extends RefCounted
## Berechnet die Laternenstandorte entlang aller Straßen – rein, testbar.
##
## Die Laternen laufen in einem Raster von [constant CityConfig.lamp_spacing]
## entlang jeder Straßenmittellinie, beidseits der Fahrbahn. An Kreuzungen
## wird ausgespart, damit die Masten nicht in die Kreuzungsfläche ragen.
## Nur Siedlungsgebiete bekommen Laternen; Landstraßen bleiben dunkel.
## Es entstehen keine Nodes, deshalb ist das Ergebnis frei testbar.

## Abstand des Mastes von der Fahrbahnmitte (Gehwegmitte).
const SIDE_OFFSET: float = 4.35
## Radius um den Kreuzungsmittelpunkt, in dem keine Laternen stehen.
const INTERSECTION_CLEARANCE: float = 13.0
## Abstand zum Kartenrand, den die Laternen nicht überschreiten.
const EDGE_MARGIN: float = 4.0
## Zwei Seiten je Straße: links und rechts der Mittellinie.
const SIDES: Array[float] = [-1.0, 1.0]
## Halfen der Blockfach-Kante: der Mast steht im angrenzenden Fach.
const HALF: float = 0.5

## Laternenart je Zone (A1.2): Kern = Doppellaterne, Industrie =
## Strassenlaterne, Vorort/Park = alte Laterne.
enum Kind { STANDARD, DOUBLE, OLD }

## Fußpunkte der Masten, y = 0.
var positions: Array[Vector3] = []
## true = warme Laterne, false = kühle; wechselt in Erzeugungsreihenfolge.
var warm: Array[bool] = []
## Farbe je Laterne: [constant NeonPalette.LAMP_WARM] oder
## [constant NeonPalette.LAMP_COOL], indexgleich mit [member positions].
var colors: Array[Color] = []
## Art je Laterne (GLB-Mast), indexgleich mit [member positions].
var kinds: Array[Kind] = []
## Richtung je Laterne, in die der Ausleger zeigt (zur Fahrbahnmitte),
## indexgleich mit [member positions].
var facings: Array[Vector3] = []


## Legt alle Laternen aus dem Straßennetz fest.
static func build(network: RoadNetwork) -> LampLayout:
	var layout := LampLayout.new()
	for x: float in network.road_lines_x:
		layout._add_line(network, true, x)
	for z: float in network.road_lines_z:
		layout._add_line(network, false, z)
	return layout


## Laterne in [line] (Fahrbahnmitte) entlang der Achse; [along_z] = NS-Straße.
func _add_line(network: RoadNetwork, along_z: bool, line: float) -> void:
	var limit: float = network.config.half_extent - EDGE_MARGIN
	var t: float = -limit
	while t <= limit:
		if not _near_intersection(network, along_z, line, t):
			for side: float in SIDES:
				if _lamp_allowed(network, along_z, line, t, side):
					var point := _lamp_point(line, t, side, along_z)
					_append(point, _facing(side, along_z), _kind_at(network, point))
		t += network.config.lamp_spacing


## Laterne auf einer Strasse: quer [line], längs [t]; [side] = Straßenseite.
func _lamp_point(line: float, t: float, side: float, along_z: bool) -> Vector3:
	if along_z:
		return Vector3(line + side * SIDE_OFFSET, 0.0, t)
	return Vector3(t, 0.0, line + side * SIDE_OFFSET)


## true, wenn bei [t] auf der Seite [side] eine Laterne stehen darf: nur im
## Siedlungsgebiet des Blockfach, das den Mast aufnimmt.
func _lamp_allowed(network: RoadNetwork, along_z: bool, line: float, t: float, side: float) -> bool:
	var across: float = line + side * network.config.block_spacing * HALF
	var cell: Vector2 = Vector2(across, t) if along_z else Vector2(t, across)
	return network.settlement_at(cell)


## Steht [t] längs der Straße in [line] in der Nähe einer Kreuzung?
func _near_intersection(network: RoadNetwork, along_z: bool, line: float, t: float) -> bool:
	for p: Vector2 in network.intersections:
		var along: float = p.y if along_z else p.x
		var across: float = p.x if along_z else p.y
		if is_equal_approx(across, line) and absf(along - t) < INTERSECTION_CLEARANCE:
			return true
	return false


## Laterne von außen anhängen ([GraphLampLayout], E4).
func add(point: Vector3, facing: Vector3, kind: Kind) -> void:
	_append(point, facing, kind)


## Laterne anhängen; die Farbe wechselt abwechselnd warm/kühl.
func _append(point: Vector3, facing: Vector3, kind: Kind) -> void:
	var is_warm: bool = positions.size() % 2 == 0
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_COOL)
	kinds.append(kind)
	facings.append(facing)


## Ausleger-Richtung der Laterne: von der Seite [side] zur Fahrbahnmitte.
func _facing(side: float, along_z: bool) -> Vector3:
	if along_z:
		return Vector3(-side, 0.0, 0.0)
	return Vector3(0.0, 0.0, -side)


## Laternenart aus der Zone des Mastfußes (A1.2); ohne Zonenkarte STANDARD.
func _kind_at(network: RoadNetwork, point: Vector3) -> Kind:
	if network.zones == null:
		return Kind.STANDARD
	match network.zones.zone_at(Vector2(point.x, point.z)):
		ZoneMap.Zone.DOWNTOWN:
			return Kind.DOUBLE
		_:
			return Kind.OLD


## Anzahl aller Laternen.
func count() -> int:
	return positions.size()
