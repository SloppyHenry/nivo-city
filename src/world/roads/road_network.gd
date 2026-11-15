class_name RoadNetwork
extends RefCounted
## Reine Geometrie des Straßenrasters: Kreuzungen, Gehwegflächen, Baugrundstücke,
## Fahrbahnmarkierungen und Überwege.
##
## Es werden keine Nodes erzeugt, deshalb ist das Ergebnis frei testbar. Alle
## Rechtecke liegen als [Rect2] in der xz-Ebene (position = min_x/min_z,
## size = Breite × Tiefe). Rechtsverkehr: die rechte Spur liegt im Verkehr in
## Fahrrichtung jeweils rechts vom Fahrbahnmittelpunkt.
##
## Mit einer [ZoneMap] (Paket 11.11) bleibt Gehweg und Markierung in den
## Siedlungsgebieten; außerhalb der Innenstadt ist die Mittellinie gestrichelt.

## Achsen: NS = Straße in z-Richtung bei festem x, EW = Straße in x-Richtung.
enum Axis { NS, EW }

const CENTER_LINE_WIDTH: float = 0.1
const CENTER_LINE_OFFSET: float = 0.13
const EDGE_LINE_WIDTH: float = 0.12
const EDGE_LINE_INSET: float = 0.35
const MARKING_GAP: float = 0.4
const STOP_LINE_DEPTH: float = 0.35
const STOP_LINE_INSET: float = 0.3
const STRIPE_WIDTH: float = 0.5
const STRIPE_LENGTH: float = 2.4
const STRIPE_STEP: float = 1.0
const STRIPE_START_INSET: float = 0.5
const STRIPE_END_INSET: float = 0.4
const SIDES: Array[float] = [-1.0, 1.0]
const HALF: float = 0.5

## Zonen mit Gehweg: die Siedlungsgebiete. Alle anderen sind Landstraßen.
const SIDEWALK_ZONES: Array[int] = [
	ZoneMap.Zone.DOWNTOWN,
	ZoneMap.Zone.SUBURB,
	ZoneMap.Zone.PARK,
]
## Zone mit durchgehender Mittellinie: nur die Innenstadt.
const SOLID_CENTER_ZONE: int = ZoneMap.Zone.DOWNTOWN
## Länge eines Mittellinien-Strichs auf der Landstraße.
const DASH_LENGTH: float = 3.4
## Abstand zweier Mittellinien-Striche auf der Landstraße.
const DASH_GAP: float = 3.0

## Konfiguration (Raster, Breiten, Abstände).
var config: CityConfig
## Zonenkarte; null bedeutet: die ganze Karte gilt als Siedlung.
var zones: ZoneMap = null
## Feste x-Werte der Straßen in z-Richtung.
var road_lines_x: Array[float] = []
## Feste z-Werte der Straßen in x-Richtung.
var road_lines_z: Array[float] = []
## Mittelpunkte aller Kreuzungen.
var intersections: Array[Vector2] = []
## Platten inklusive Gehweg (ein Rechteck je Blockfach).
var sidewalk_slabs: Array[Rect2] = []
## Baugrundstücke: Platten minus Gehwegbreite.
var building_lots: Array[Rect2] = []
## Mittellinien zwischen den Gegenverkehrsspuren.
var center_lines: Array[Rect2] = []
## Randlinien an den Fahrbahngrenzen.
var edge_lines: Array[Rect2] = []
## Haltelinien je Zufahrt.
var stop_lines: Array[Rect2] = []
## Streifen der Überwege.
var zebra_stripes: Array[Rect2] = []
## Gesamtflächen der Überwege.
var crosswalks: Array[Rect2] = []
## Achse des zugehörigen Überwegs (indexgleich mit [crosswalks]).
var crosswalk_axes: Array[int] = []
## true je Kreuzung: dort gibt es Überwege für Fußgänger (sonst: Landkreuzung).
var pedestrian_crossings: Array[bool] = []


## Erzeugt das komplette Straßennetz aus der Stadt-Konfiguration; [param zones]
## filtert die Siedlungsgebiete (null: die ganze Karte ist Siedlung).
static func build(city: CityConfig, zones: ZoneMap = null) -> RoadNetwork:
	var net := RoadNetwork.new()
	net.config = city
	net.zones = zones
	net._build_lines()
	net._build_blocks()
	net._build_segments()
	net._build_intersection_marks()
	net._carve_river()
	return net


## true, wenn ein Punkt in einem Siedlungsgebiet liegt; ohne Zonenkarte überall.
func settlement_at(point: Vector2) -> bool:
	if zones == null:
		return true
	return SIDEWALK_ZONES.has(zones.zone_at(point))


## true, wenn die Kreuzung [i] Überwege hat; indexgleich mit [member intersections].
func has_pedestrian_crossings(i: int) -> bool:
	return i >= 0 and i < pedestrian_crossings.size() and pedestrian_crossings[i]


## true, wenn eine Mittellinie dort durchgehend bleibt: nur in der Innenstadt.
func _solid_center(point: Vector2) -> bool:
	if zones == null:
		return true
	return zones.zone_at(point) == SOLID_CENTER_ZONE


## Schnet das Flussband am Südrand aus allen Rechtecklisten aus: nichts
## südlich der Uferlinie bleibt übrig, sonst würde das Wasser verdeckt.
func _carve_river() -> void:
	var shore: float = WaterPlanner.river_shore(config.half_extent)
	sidewalk_slabs.assign(_above(sidewalk_slabs, shore))
	building_lots.assign(_above(building_lots, shore))
	center_lines.assign(_above(center_lines, shore))
	edge_lines.assign(_above(edge_lines, shore))
	stop_lines.assign(_above(stop_lines, shore))
	zebra_stripes.assign(_above(zebra_stripes, shore))
	_keep_pair(crosswalks, crosswalk_axes, shore)


## Rechtecke, die nördlich der Uferlinie [shore] bleiben; südliche fliegen raus.
func _above(rects: Array[Rect2], shore: float) -> Array[Rect2]:
	var kept: Array[Rect2] = []
	for r: Rect2 in rects:
		if r.position.y >= shore:
			kept.append(r)
		elif r.end.y > shore:
			kept.append(Rect2(Vector2(r.position.x, shore), Vector2(r.size.x, r.end.y - shore)))
	return kept


## Behält von zwei gleichen Listen nur die Rechtecke nördlich der Uferlinie;
## die zweite Liste bleibt in derselben Reihenfolgeindex-Ordnung.
func _keep_pair(rects: Array[Rect2], axes: Array[int], shore: float) -> void:
	var kept: Array[Rect2] = []
	var lines: Array[int] = []
	for i: int in rects.size():
		var r: Rect2 = rects[i]
		if r.position.y >= shore:
			kept.append(r)
			lines.append(axes[i])
		elif r.end.y > shore:
			kept.append(Rect2(Vector2(r.position.x, shore), Vector2(r.size.x, r.end.y - shore)))
			lines.append(axes[i])
	rects.assign(kept)
	axes.assign(lines)


## Rect2 mit Mittelpunkt und Größe (in der xz-Ebene).
static func rect_centered(center: Vector2, rect_size: Vector2) -> Rect2:
	return Rect2(center - rect_size * 0.5, rect_size)


## Halbe Kantenlänge der Karte.
func half_extent() -> float:
	return config.half_extent


## Kreuzungslinien und Kreuzungspunkte aus dem Raster.
func _build_lines() -> void:
	var half: float = float(config.grid_count - 1) * 0.5
	for i: int in config.grid_count:
		var p: float = (float(i) - half) * config.block_spacing
		road_lines_x.append(p)
		road_lines_z.append(p)
	for x: float in road_lines_x:
		for z: float in road_lines_z:
			intersections.append(Vector2(x, z))


## Ränder der Blockfächer: außen der Kartenrand, innen die Straßenmittellinien.
func _bounds(lines: Array[float]) -> Array[float]:
	var result: Array[float] = [-config.half_extent]
	result.append_array(lines)
	result.append(config.half_extent)
	return result


## Platten und Baugrundstücke je Blockfach zwischen zwei Straßenmittellinien.
## Gehwegplatten gibt es nur in Siedlungsgebieten; auf dem Land bleibt der
## Streifen zwischen Fahrbahn und Grundstück natur.
func _build_blocks() -> void:
	var bx: Array[float] = _bounds(road_lines_x)
	var bz: Array[float] = _bounds(road_lines_z)
	var r: float = config.road_half_width
	for i: int in bx.size() - 1:
		var x0: float = bx[i] + (r if i > 0 else 0.0)
		var x1: float = bx[i + 1] - (r if i + 1 < bx.size() - 1 else 0.0)
		for j: int in bz.size() - 1:
			var z0: float = bz[j] + (r if j > 0 else 0.0)
			var z1: float = bz[j + 1] - (r if j + 1 < bz.size() - 1 else 0.0)
			var slab := Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0))
			if settlement_at(slab.get_center()):
				sidewalk_slabs.append(slab)
			building_lots.append(slab.grow(-config.sidewalk_width))


## Fahrbahnabschnitte zwischen den Kreuzungen (an den Kreuzungen gekürzt).
func _build_segments() -> void:
	var trim: float = config.stop_offset() + MARKING_GAP
	for x: float in road_lines_x:
		_add_road(x, _bounds(road_lines_z), trim, Axis.NS)
	for z: float in road_lines_z:
		_add_road(z, _bounds(road_lines_x), trim, Axis.EW)


## Ein Abschnitt einer Straße von [start] bis [end] (entlang der Achse).
func _add_road(line: float, bounds: Array[float], trim: float, axis: Axis) -> void:
	for k: int in bounds.size() - 1:
		var start: float = bounds[k] + (trim if k > 0 else 0.0)
		var end: float = bounds[k + 1] - (trim if k + 1 < bounds.size() - 1 else 0.0)
		var mid: float = (start + end) * 0.5
		_add_line_pair(line, start, end, axis, mid)


## Mittellinie und Randlinien für einen Abschnitt; je Seite eine Linie.
## Die Mittellinie liegt seitlich der Fahrbahnmitte im angrenzenden Blockfach,
## darum entscheidet jedes Fach, ob der Strich durchgehend oder gestrichelt ist.
func _add_line_pair(line: float, start: float, end: float, axis: Axis, mid: float) -> void:
	var length: float = end - start
	for side: float in SIDES:
		var across: float = line + side * config.block_spacing * HALF
		var cell: Vector2 = Vector2(across, mid) if axis == Axis.NS else Vector2(mid, across)
		var center_x: float = line + side * CENTER_LINE_OFFSET
		var edge_x: float = line + side * (config.road_half_width - EDGE_LINE_INSET)
		if _solid_center(cell):
			center_lines.append(_strip(center_x, mid, CENTER_LINE_WIDTH, length, axis))
		else:
			_add_dashes(center_x, start, end, axis)
		edge_lines.append(_strip(edge_x, mid, EDGE_LINE_WIDTH, length, axis))


## Mittellinien-Striche von [start] bis [end]; der letzte Strich bleibt kürzer.
func _add_dashes(across: float, start: float, end: float, axis: Axis) -> void:
	var t: float = start
	while t < end:
		var dash: float = minf(DASH_LENGTH, end - t)
		var center: float = t + dash * 0.5
		center_lines.append(_strip(across, center, CENTER_LINE_WIDTH, dash, axis))
		t += dash + DASH_GAP


## Rechteck eines Linienstreifens: [across] quer zur Achse, [along] längs.
func _strip(across: float, along: float, width: float, length: float, axis: Axis) -> Rect2:
	if axis == Axis.NS:
		return rect_centered(Vector2(across, along), Vector2(width, length))
	return rect_centered(Vector2(along, across), Vector2(length, width))


## Haltelinien und Überwege aller Kreuzungen. Auf dem Land bleiben Haltelinien
## und Streifen weg (kein Gehweg zum Queren); die Überweg-Flächen bleiben als
## Daten, damit die Index-ordnung von Ampeln und Autos unverändert bleibt.
func _build_intersection_marks() -> void:
	for c: Vector2 in intersections:
		var settlement: bool = settlement_at(c)
		pedestrian_crossings.append(settlement)
		if settlement:
			_add_stop_lines(c)
		_add_crosswalks(c, settlement)


## Vier Haltelinien (je Fahrtrichtung eine) um eine Kreuzung.
func _add_stop_lines(c: Vector2) -> void:
	var s: float = config.stop_offset()
	var lane: float = config.road_half_width * 0.5
	var w: float = config.road_half_width - STOP_LINE_INSET
	stop_lines.append(rect_centered(c + Vector2(-lane, -s), Vector2(w, STOP_LINE_DEPTH)))
	stop_lines.append(rect_centered(c + Vector2(lane, s), Vector2(w, STOP_LINE_DEPTH)))
	stop_lines.append(rect_centered(c + Vector2(-s, lane), Vector2(STOP_LINE_DEPTH, w)))
	stop_lines.append(rect_centered(c + Vector2(s, -lane), Vector2(STOP_LINE_DEPTH, w)))


## Zwei Überwege je Kreuzung (über die NS- und die EW-Straße) mit Streifen.
## Die Streifen kommen nur in Siedlungsgebiete: auf dem Land ist der Überweg
## eine Datenfläche ohne Zeichnung.
func _add_crosswalks(c: Vector2, marked: bool) -> void:
	var off: float = config.crosswalk_offset()
	var r: float = config.road_half_width
	for side: float in SIDES:
		var cz: float = c.y + side * off
		crosswalks.append(rect_centered(Vector2(c.x, cz), Vector2(2.0 * r, STRIPE_LENGTH)))
		crosswalk_axes.append(Axis.NS)
		if marked:
			var t: float = -r + STRIPE_START_INSET
			while t <= r - STRIPE_END_INSET:
				zebra_stripes.append(
					rect_centered(Vector2(c.x + t, cz), Vector2(STRIPE_WIDTH, STRIPE_LENGTH))
				)
				t += STRIPE_STEP
		var cx: float = c.x + side * off
		crosswalks.append(rect_centered(Vector2(cx, c.y), Vector2(STRIPE_LENGTH, 2.0 * r)))
		crosswalk_axes.append(Axis.EW)
		if marked:
			var u: float = -r + STRIPE_START_INSET
			while u <= r - STRIPE_END_INSET:
				zebra_stripes.append(
					rect_centered(Vector2(cx, c.y + u), Vector2(STRIPE_LENGTH, STRIPE_WIDTH))
				)
				u += STRIPE_STEP
