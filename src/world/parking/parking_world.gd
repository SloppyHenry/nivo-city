class_name ParkingWorld
extends Node3D
## All car parks of the city with what can be seen and used of them: one [ParkingSiteView] per
## site, the lowered booms as obstacles for cars, and where the machines are. Child of
## [CityLife], built anew when the city changes in build mode ([method attach]).

const NAME := "Parkanlagen"
const LOOK_EVERY := 0.25
## Of a lowered boom: height of its lower edge above the ground, height and half thickness (m).
const BOOM_Y := 0.6
const BOOM_TOP := 0.5
const BOOM_HALF := 0.06
## Numbers per barrier in the answer of Rust.
const GATE := 7

var views: Array[ParkingSiteView] = []
## Geometry of the sites (`ParkingNative`), without anybody's cars or money.
var native: RefCounted = null
var solids: SolidWorld = null
var _stamp := ""
## Booms that are down elsewhere ([WorksGates]): the solids keep one list.
var _others := PackedVector3Array()
var _state: Dictionary = {}
var _look := 0.0


## The car parks among [param placed]; nothing for a server or without the library.
static func attach(life: CityLife, placed: Array[GlbPlacement]) -> void:
	if life.server or not ClassDB.class_exists(ParkingSites.NATIVE):
		return
	var node := life.get_node_or_null(NAME) as ParkingWorld
	if node == null:
		node = ParkingWorld.new()
		node.name = NAME
		life.add_child(node)
	node.solids = life.solids
	node.place(placed)


func place(placed: Array[GlbPlacement]) -> void:
	var sites := placed.filter(ParkingModels.is_site)
	var stamp := str(sites.map(func(p: GlbPlacement) -> String: return p.model + str(p.transform)))
	if stamp != _stamp:
		_stamp = stamp
		_build(sites)
	_set_booms()


func _build(sites: Array[GlbPlacement]) -> void:
	for view: ParkingSiteView in views:
		view.queue_free()
	views.clear()
	native = ClassDB.instantiate(ParkingSites.NATIVE)
	for p: GlbPlacement in sites:
		var entry := ParkingSites.entry("%s/%s" % [p.group, p.model], p.transform)
		var one: RefCounted = ClassDB.instantiate(ParkingSites.NATIVE)
		one.call(&"set_sites", JSON.stringify([entry]))
		var names: PackedStringArray = one.call(&"site_names")
		if names.is_empty():
			continue
		var view := ParkingSiteView.create(p, names[0])
		var raw: PackedFloat64Array = one.call(&"gates", names[0])
		for i: int in range(0, raw.size(), GATE):
			view.gates.append(Vector3(raw[i], raw[i + 5], raw[i + 1]))
		views.append(view)
		add_child(view)
	var all := sites.map(
		func(p: GlbPlacement) -> Dictionary:
			return ParkingSites.entry("%s/%s" % [p.group, p.model], p.transform)
	)
	native.call(&"set_sites", JSON.stringify(all))
	_show()


## The state of all sites from the server (`parken_stand`, `anlagen`).
func show_state(sites: Array) -> void:
	_state.clear()
	for s: Variant in sites:
		if s is Dictionary:
			_state[str(s.get("id", ""))] = s
	_show()
	_set_booms()


func _show() -> void:
	for view: ParkingSiteView in views:
		var s: Dictionary = _state.get(view.site, {})
		view.show_state(int(s.get("frei", -1)), s.get("schranken", []) as Array)


## Pairs of end points of the booms outside the car parks.
func set_other_booms(ends: PackedVector3Array) -> void:
	_others = ends
	_set_booms()


## Cars run into the booms that are down; without news of the server all are open.
func _set_booms() -> void:
	if solids == null or native == null:
		return
	var ends := _others.duplicate()
	for view: ParkingSiteView in views:
		var up: Array = _state.get(view.site, {}).get("schranken", [])
		var raw: PackedFloat64Array = native.call(&"gates", view.site)
		for i: int in up.size():
			var at := i * GATE
			if int(up[i]) == 1 or at + GATE > raw.size():
				continue
			var mid := Vector3(raw[at], raw[at + 5] + BOOM_Y, raw[at + 1])
			var side := Vector3(raw[at + 3], 0.0, -raw[at + 2]) * raw[at + 4] * 0.5
			ends.append(mid - side)
			ends.append(mid + side)
	solids.set_booms(ends, BOOM_HALF, BOOM_TOP)


## `[site, "ein" | "aus"]` of the machine a car at [param at] can use; empty without one.
func machine(at: Vector3) -> PackedStringArray:
	if native == null:
		return PackedStringArray()
	return native.call(&"machine", Vector2(at.x, at.z), at.y)


## Site whose plot holds (x, z); "" outside.
func site_at(at: Vector2) -> String:
	for view: ParkingSiteView in views:
		var local := view.transform.affine_inverse() * Vector3(at.x, view.position.y, at.y)
		if BuildingAssets.rect(view.key).has_point(Vector2(local.x, local.z)):
			return view.site
	return ""


func _process(delta: float) -> void:
	_look -= delta
	if _look > 0.0 or views.is_empty():
		return
	_look = LOOK_EVERY
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for view: ParkingSiteView in views:
		view.look_from(cam.global_position)
