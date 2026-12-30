class_name WorksGates
extends Node3D
## The barriers of the works gates on the map. They go up by themselves for a car; the server
## ([WorksDesk]) says when, so everyone sees the same, and a boom that is down stops cars.

const NAME := "Werktore"
const BOOM := "_schranke_"
const LOOK_EVERY := 0.1

## [{id, booms: Array[ParkingBoom], ends: PackedVector3Array}]
var gates: Array[Dictionary] = []
var _parking: ParkingWorld = null
var _stamp := ""
var _shut := PackedVector3Array()
var _look := 0.0


## The gates among [param placed]; nothing for a server or without the library.
static func attach(life: CityLife, placed: Array[GlbPlacement]) -> void:
	if life.server or not ClassDB.class_exists(WorksState.NATIVE):
		return
	var node := life.get_node_or_null(NAME) as WorksGates
	if node == null:
		node = WorksGates.new()
		node.name = NAME
		life.add_child(node)
	node._parking = life.get_node_or_null(ParkingWorld.NAME) as ParkingWorld
	node.place(placed)


func place(placed: Array[GlbPlacement]) -> void:
	var mine: Array[GlbPlacement] = []
	for p: GlbPlacement in placed:
		var layout: Dictionary = WorksState.layouts().get(WorksState.key_of(p), {})
		if layout.has("schranken"):
			mine.append(p)
	var stamp := str(mine.map(func(p: GlbPlacement) -> String: return p.model + str(p.transform)))
	if stamp != _stamp:
		_stamp = stamp
		gates.clear()
		for n: Node in get_children():
			n.queue_free()
		for p: GlbPlacement in mine:
			_build(p)
	_shut.clear()
	_block(true)


func _build(p: GlbPlacement) -> void:
	var key := WorksState.key_of(p)
	var scene := load(BuildingAssets.path(key)) as PackedScene
	if scene == null:
		return
	var root := scene.instantiate() as Node3D
	var booms: Array[ParkingBoom] = []
	var ends := PackedVector3Array()
	var parts := root.find_children("*" + BOOM + "*", "MeshInstance3D", true, false)
	for raw: Dictionary in WorksState.layouts()[key]["schranken"]:
		var mid := Vector3(raw["at"][0], ParkingWorld.BOOM_Y, raw["at"][1])
		var side := Vector3(float(raw["breite_m"]) * 0.5, 0.0, 0.0)
		ends.append(p.transform * (mid - side))
		ends.append(p.transform * (mid + side))
		for n: Node in parts:
			var at := InteriorModel._local_pos(root, n as Node3D)
			if signf(at.x) == signf(mid.x):
				var boom := ParkingBoom.of_part(
					n as MeshInstance3D, p.transform * Transform3D(Basis(), at)
				)
				booms.append(boom)
				add_child(boom)
	root.free()
	gates.append({"id": WorksState.id_of(key, p.transform.origin), "booms": booms, "ends": ends})


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or gates.is_empty():
		return
	_look = LOOK_EVERY
	for g: Dictionary in gates:
		var up: Array = WorksState.of(g["id"])["schranken"]
		var booms: Array[ParkingBoom] = g["booms"]
		for i: int in booms.size():
			booms[i].wanted = i < up.size() and int(up[i]) == 1
	_block(false)


## Cars run into the booms that are down; without news of the server all are open.
func _block(again: bool) -> void:
	var ends := PackedVector3Array()
	for g: Dictionary in gates:
		var up: Array = WorksState.of(g["id"])["schranken"]
		for i: int in up.size():
			if int(up[i]) == 0:
				ends.append(g["ends"][i * 2])
				ends.append(g["ends"][i * 2 + 1])
	if _parking != null and (again or ends != _shut):
		_shut = ends
		_parking.set_other_booms(ends)
