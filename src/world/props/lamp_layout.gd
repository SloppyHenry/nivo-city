class_name LampLayout
extends RefCounted
## Berechnet die Laternenstandorte entlang aller Straßen – rein, testbar.
##
## Die Laternen laufen in einem Raster von [constant CityConfig.lamp_spacing]
## entlang jeder Straßenmittellinie, beidseits der Fahrbahn. An Kreuzungen
## wird ausgespart, damit die Masten nicht in die Kreuzungsfläche ragen.
## Es entstehen keine Nodes, deshalb ist das Ergebnis frei testbar.

## Abstand des Mastes von der Fahrbahnmitte (Gehwegmitte).
const SIDE_OFFSET: float = 4.35
## Radius um den Kreuzungsmittelpunkt, in dem keine Laternen stehen.
const INTERSECTION_CLEARANCE: float = 13.0
## Abstand zum Kartenrand, den die Laternen nicht überschreiten.
const EDGE_MARGIN: float = 4.0
## Zwei Seiten je Straße: links und rechts der Mittellinie.
const SIDES: Array[float] = [-1.0, 1.0]

## Fußpunkte der Masten, y = 0.
var positions: Array[Vector3] = []
## true = warme Laterne, false = kühle; wechselt in Erzeugungsreihenfolge.
var warm: Array[bool] = []
## Farbe je Laterne: [constant NeonPalette.LAMP_WARM] oder
## [constant NeonPalette.LAMP_COOL], indexgleich mit [member positions].
var colors: Array[Color] = []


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
				var point := Vector3.ZERO
				if along_z:
					point = Vector3(line + side * SIDE_OFFSET, 0.0, t)
				else:
					point = Vector3(t, 0.0, line + side * SIDE_OFFSET)
				_append(point)
		t += network.config.lamp_spacing


## Steht [t] längs der Straße in [line] in der Nähe einer Kreuzung?
func _near_intersection(
	network: RoadNetwork, along_z: bool, line: float, t: float
) -> bool:
	for p: Vector2 in network.intersections:
		var along: float = p.y if along_z else p.x
		var across: float = p.x if along_z else p.y
		if is_equal_approx(across, line) and absf(along - t) < INTERSECTION_CLEARANCE:
			return true
	return false


## Laterne anhängen; die Farbe wechselt abwechselnd warm/kühl.
func _append(point: Vector3) -> void:
	var is_warm: bool = positions.size() % 2 == 0
	positions.append(point)
	warm.append(is_warm)
	colors.append(NeonPalette.LAMP_WARM if is_warm else NeonPalette.LAMP_COOL)


## Anzahl aller Laternen.
func count() -> int:
	return positions.size()
