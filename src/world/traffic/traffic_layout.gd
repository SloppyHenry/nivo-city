class_name TrafficLayout
extends RefCounted
## Computes positions and orientation of all vehicle and pedestrian lights.
##
## Pure and testable: no nodes are created, only same-index arrays.
## Right-hand traffic: the vehicle light stands per driving direction to the right of the
## roadway center and before the stop line. The pedestrian lights stand at the
## crossings and shine across the crossed street.

## Lateral distance of the pole to the right of the roadway center.
const POLE_SIDE: float = 0.45
## Distance of the pole behind the stop line (before the junction).
const POLE_BACK: float = 1.0
## Horizontal distance between pole and signal head of the arm (m).
const ARM_LENGTH: float = 3.0
## Minimum distance of the signal head to the right of the roadway center (m).
const LAMP_MIN_SIDE: float = 0.8
## Distance of the pedestrian light from the center of the crossed street.
const PED_NEAR: float = 4.45
## Lateral offset of the pedestrian light along the crossed street.
const PED_FAR: float = 7.1
## The four driving directions of the incoming vehicle lights.
const TRAVEL_DIRS: Array[Vector3] = [
	Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)
]
## Both sides of an axis: direction and opposite direction.
const SIGNS: Array[float] = [-1.0, 1.0]
## Threshold from which a direction counts as the north-south axis.
const HALF: float = 0.5

## Pole bases of the vehicle lights, y = 0.
var vehicle_positions: Array[Vector3] = []
## Driving direction of the incoming cars, same index as [member vehicle_positions].
var vehicle_dirs: Array[Vector3] = []
## Axis of the street it belongs to ([enum TrafficPhaseModel.Axis], same index).
var vehicle_axes: Array[int] = []
## Index of the junction the light stands at, same index.
var vehicle_intersections: Array[int] = []

## Pole bases of the pedestrian lights, y = 0.
var ped_positions: Array[Vector3] = []
## Direction the signal shines (across the street), same index.
var ped_facings: Array[Vector3] = []
## Axis of the crossed street ([enum TrafficPhaseModel.Axis], same index).
var ped_road_axes: Array[int] = []
## Index of the junction the light belongs to, same index.
var ped_intersections: Array[int] = []
## Number of junctions [member vehicle_intersections] points to.
var intersection_count: int = 0
## Graph node per junction (empty in the old network).
var intersection_nodes: Array[int] = []
## Incoming edge per vehicle light, same index.
var vehicle_edges: Array[int] = []
## Block spacing of the map (for quarter batches of the traffic light housings).
var block_spacing: float = QuarterBatchNode.DEFAULT_SPACING


## Right side of [dir] in driving direction (example: (0,0,1) -> (-1,0,0)).
static func right_of(dir: Vector3) -> Vector3:
	return dir.cross(Vector3.UP)


## Lateral distance of the pole from the roadway center at half roadway width
## [half]: at the edge; on narrow streets farther out, so the head hangs over the
## incoming roadway half instead of over the opposite side.
static func mast_side(half: float) -> float:
	return maxf(half + POLE_SIDE, ARM_LENGTH + LAMP_MIN_SIDE)


## The junctions whose vehicle lights lie closer than [distance] to [origin],
## as a set of junction indices.
func near_intersections(origin: Vector3, distance: float) -> Dictionary:
	var result := Dictionary()
	var limit := distance * distance
	for k: int in vehicle_count():
		if (vehicle_positions[k] - origin).length_squared() <= limit:
			result[vehicle_intersections[k]] = true
	return result


## Number of all vehicle lights.
func vehicle_count() -> int:
	return vehicle_positions.size()


## Number of all pedestrian lights.
func ped_count() -> int:
	return ped_positions.size()


## Lamp indices per junction, same index as the lamps of the traffic light MultiMesh:
## the [lamps_per_vehicle] lamps per vehicle light, then the [lamps_per_ped]
## lamps per pedestrian light. A phase change only needs the lamps
## of its junction.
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
