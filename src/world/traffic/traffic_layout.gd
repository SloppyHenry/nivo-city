class_name TrafficLayout
extends RefCounted
## Berechnet Standorte und Ausrichtung aller Fahrzeug- und Fußgängerampeln.
##
## Rein und testbar: es entstehen keine Nodes, nur indexgleiche Arrays.
## Rechtsverkehr: Die Fahrzeugampel steht je Fahrtrichtung rechts von der
## Fahrbahnmitte und vor der Haltelinie. Die Fußgängerampeln stehen an den
## Überwegen und leuchten quer über die gequerte Straße.

## Seitlicher Abstand des Mastes rechts von der Fahrbahnmitte.
const POLE_SIDE: float = 0.45
## Abstand des Mastes hinter der Haltelinie (vor der Kreuzung).
const POLE_BACK: float = 1.0
## Abstand der Fußgängerampel von der Mitte der gequerten Straße.
const PED_NEAR: float = 4.45
## Querversatz der Fußgängerampel längs der gequerten Straße.
const PED_FAR: float = 7.1
## Die vier Fahrtrichtungen der ankommenden Fahrzeugampeln.
const TRAVEL_DIRS: Array[Vector3] = [
	Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)
]
## Beide Seiten einer Achse: Richtung und Gegenrichtung.
const SIGNS: Array[float] = [-1.0, 1.0]
## Schwelle, ab der eine Richtung als Nord-Süd-Achse gilt.
const HALF: float = 0.5

## Mastfüße der Fahrzeugampeln, y = 0.
var vehicle_positions: Array[Vector3] = []
## Fahrtrichtung der ankommenden Autos, indexgleich mit [member vehicle_positions].
var vehicle_dirs: Array[Vector3] = []
## Achse der zugehörigen Straße ([constant RoadNetwork.Axis], indexgleich).
var vehicle_axes: Array[int] = []
## Index der Kreuzung, an der die Ampel steht, indexgleich.
var vehicle_intersections: Array[int] = []

## Mastfüße der Fußgängerampeln, y = 0.
var ped_positions: Array[Vector3] = []
## Richtung, in die das Signal leuchtet (quer über die Straße), indexgleich.
var ped_facings: Array[Vector3] = []
## Achse der gequerten Straße ([constant RoadNetwork.Axis], indexgleich).
var ped_road_axes: Array[int] = []
## Index der Kreuzung, zu der die Ampel gehört, indexgleich.
var ped_intersections: Array[int] = []
## Anzahl der Kreuzungen, auf die [member vehicle_intersections] zeigt.
var intersection_count: int = 0
## Neue Stadt (E4): Graph-Knoten je Kreuzung (leer im alten Netz).
var intersection_nodes: Array[int] = []
## Neue Stadt (E4): ankommende Kante je Fahrzeugampel, indexgleich.
var vehicle_edges: Array[int] = []
## Blockabstand der Karte (für Viertel-Batches der Ampelgehäuse, A1.4).
var block_spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Legt alle Ampeln aus dem Straßennetz fest.
static func build(network: RoadNetwork) -> TrafficLayout:
	var layout := TrafficLayout.new()
	layout.intersection_count = network.intersections.size()
	layout.block_spacing = network.config.block_spacing
	for i: int in network.intersections.size():
		layout._add_vehicle_lights(network, i)
		if network.has_pedestrian_crossings(i):
			layout._add_ped_lights(i, network.intersections[i])
	return layout


## Rechte Seite von [dir] in Fahrtrichtung (Beispiel: (0,0,1) -> (-1,0,0)).
static func right_of(dir: Vector3) -> Vector3:
	return dir.cross(Vector3.UP)


## Die Kreuzungen, deren Fahrzeugampeln näher als [distance] an [origin]
## liegen, als Menge mit den Kreuzungs-Indizes.
func near_intersections(origin: Vector3, distance: float) -> Dictionary:
	var result := Dictionary()
	var limit := distance * distance
	for k: int in vehicle_count():
		if (vehicle_positions[k] - origin).length_squared() <= limit:
			result[vehicle_intersections[k]] = true
	return result


## Vier Fahrzeugampeln je Kreuzung: je Fahrtrichtung eine rechts der Spur.
func _add_vehicle_lights(network: RoadNetwork, i: int) -> void:
	var c := Vector3(network.intersections[i].x, 0.0, network.intersections[i].y)
	var back: float = network.config.stop_offset() + POLE_BACK
	var side: float = network.config.road_half_width + POLE_SIDE
	for dir: Vector3 in TRAVEL_DIRS:
		var pos: Vector3 = c - dir * back + right_of(dir) * side
		var axis: int = RoadNetwork.Axis.NS if absf(dir.z) > HALF else RoadNetwork.Axis.EW
		vehicle_positions.append(pos)
		vehicle_dirs.append(dir)
		vehicle_axes.append(axis)
		vehicle_intersections.append(i)


## Vier Fußgängerampeln je Kreuzung: je Überwegseite zwei Masten.
func _add_ped_lights(i: int, c2: Vector2) -> void:
	for sz: float in SIGNS:
		for sx: float in SIGNS:
			var pos := Vector3(c2.x + sx * PED_NEAR, 0.0, c2.y + sz * PED_FAR)
			ped_positions.append(pos)
			ped_facings.append(Vector3(-sx, 0.0, 0.0))
			ped_road_axes.append(RoadNetwork.Axis.NS)
			ped_intersections.append(i)
	for sx: float in SIGNS:
		for sz: float in SIGNS:
			var pos := Vector3(c2.x + sx * PED_FAR, 0.0, c2.y + sz * PED_NEAR)
			ped_positions.append(pos)
			ped_facings.append(Vector3(0.0, 0.0, -sz))
			ped_road_axes.append(RoadNetwork.Axis.EW)
			ped_intersections.append(i)


## Anzahl aller Fahrzeugampeln.
func vehicle_count() -> int:
	return vehicle_positions.size()


## Anzahl aller Fußgängerampeln.
func ped_count() -> int:
	return ped_positions.size()


## Lampen-Indizes je Kreuzung, indexgleich den Lampen des Ampel-MultiMesh:
## die [lamps_per_vehicle] Lampen je Fahrzeugampel, dann die [lamps_per_ped]
## Lampen je Fußgängerampel. Ein Phasenwechsel braucht nur die Lampen
## seiner Kreuzung.
func lamp_groups(lamps_per_vehicle: int, lamps_per_ped: int) -> Array[PackedInt32Array]:
	var groups: Array[PackedInt32Array] = []
	groups.resize(intersection_count)
	var offset: int = vehicle_count() * lamps_per_vehicle
	for k: int in vehicle_count():
		for j: int in lamps_per_vehicle:
			groups[vehicle_intersections[k]].append(k * lamps_per_vehicle + j)
	for m: int in ped_count():
		for j: int in lamps_per_ped:
			groups[ped_intersections[m]].append(offset + m * lamps_per_ped + j)
	return groups
