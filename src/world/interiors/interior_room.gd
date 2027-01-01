class_name InteriorRoom
extends Node3D
## A visible interior: hangs finished floor data from
## [InteriorModel] onto nodes (meshes, collision, light). Heavy work
## (cutting, trimesh) is in the [InteriorLoader]; only main thread work here.
## Sits at the building's location, children are model local.

signal floor_shown(floor_index: int, stats: Dictionary)

## Distance of the arrival point behind the door (m).
const ARRIVE := 1.2

var model: InteriorModel = null
var current_floor := -1
## Last readout: {"ms" (attaching), "bau_ms" (thread), "dreiecke", "lichter", "formen"}.
var stats: Dictionary = {}

var lifts: Array[InteriorLift] = []
## Elevators get key W (entrance to the apartments); set before the first floor.
var home_key := false
## Show the floor shell (figure is inside, city shell off).
var shell_shown := false
var _shell_node: Node3D = null
var _ceiling_node: Node3D = null
var _floor_node: Node3D = null
var _picker: InteriorLightPicker = null
## Hides the city behind the walls while the figure is inside.
var _walls: RoomOccluder = null
## Stands in a house of the city that still looks closed from outside.
var _walk_in := false


func _init(walk_in: bool = false) -> void:
	_walk_in = walk_in


## Shows [data] (from [method InteriorModel.floor_data]) of [m]; the old floor is dropped.
func show_floor(m: InteriorModel, data: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	model = m
	if _floor_node != null:
		_floor_node.queue_free()
	current_floor = int(data["etage"])
	_floor_node = Node3D.new()
	_floor_node.name = "Etage%d" % current_floor
	var body := StaticBody3D.new()
	body.name = "Kollision"
	_floor_node.add_child(body)
	for mesh: ArrayMesh in data["meshes"]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		InteriorLook.apply(mi)
		_floor_node.add_child(mi)
	_shell_node = Node3D.new()
	_shell_node.name = "Huelle"
	_shell_node.visible = shell_shown
	for mesh: ArrayMesh in data.get("huelle", []):
		var hull := MeshInstance3D.new()
		hull.mesh = mesh
		InteriorLook.apply(hull)
		_shell_node.add_child(hull)
	_floor_node.add_child(_shell_node)
	_ceiling_node = Node3D.new()
	_ceiling_node.name = "Decke"
	for mesh: ArrayMesh in data.get("decke", []):
		var ceil_mi := MeshInstance3D.new()
		ceil_mi.mesh = mesh
		ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		InteriorLook.apply(ceil_mi)
		_ceiling_node.add_child(ceil_mi)
	_floor_node.add_child(_ceiling_node)
	for shape: Shape3D in data["formen"]:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	InteriorFurniture.add_shapes(data.get("moebel", []), body)
	_add_lift_floors(body)
	InteriorFurniture.place(data.get("moebel", []), _floor_node)
	HouseFurniture.hang(data.get("einrichtung", []), _floor_node, data["lichter"], true)
	var furnished := not (data.get("einrichtung", []) as Array).is_empty()
	_add_lights(data["lichter"], furnished)
	VenueLights.hang_tubes(data.get("neon", []), _floor_node)
	InteriorLeaves.hang(m, current_floor, _floor_node)
	InteriorStairwell.hang(m, current_floor, _floor_node)
	_walls = RoomOccluder.hang(data.get("waende", PackedVector3Array()), _floor_node)
	add_child(_floor_node)
	_place_lifts()
	_open_house()
	stats = {
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0,
		"bau_ms": float(data["ms"]),
		"dreiecke": int(data["dreiecke"]),
		"lichter": (data["lichter"] as Array).size(),
		"formen": body.get_child_count(),
	}
	floor_shown.emit(current_floor, stats)


func floors() -> int:
	return model.floors if model != null else 1


func floor_y(index: int) -> float:
	return model.floor_y(index)


## Is [world_pos] on the way to a door? Some doors sit far behind the front of
## the building (porches, forecourts); the way from the front counts as well, but not at a ride.
func at_entrance(world_pos: Vector3) -> bool:
	if model == null:
		return false
	var p := to_local(world_pos)
	var b := AABB() if RideModel.known(model.key) else model.bounds
	for d: Dictionary in model.entry.get("tueren", []):
		var door: Vector3 = d["pos"]
		var out: Vector3 = d["richtung"]
		var edge := Vector3(
			b.end.x if out.x > 0.0 else b.position.x, 0.0, b.end.z if out.z > 0.0 else b.position.z
		)
		var reach := maxf((edge - door).dot(out), 0.0) + 1.2
		var rel := Vector3(p.x - door.x, 0.0, p.z - door.z)
		var along := rel.dot(out)
		if along >= 0.0 and along <= reach and (rel - out * along).length() <= 1.2:
			return true
	return false


## Floor of a figure at [world_pos]; in stair houses taken from its height.
func floor_of(world_pos: Vector3) -> int:
	var levels := model.stair_levels() if model != null else 0
	if levels == 0:
		return current_floor
	return InteriorMesh.floor_of(to_local(world_pos).y, model.floor_height, levels)


## Arrival point inside behind door [door] on the current floor.
func arrival(door := 0) -> Vector3:
	var d: Dictionary = (model.entry["tueren"] as Array)[door]
	var p: Vector3 = d["pos"] - (d["richtung"] as Vector3) * ARRIVE
	return Vector3(p.x, floor_y(maxi(current_floor, 0)), p.z)


## Point in front of door [door] outside (floor 0).
func exit_point(door := 0) -> Vector3:
	var d: Dictionary = (model.entry["tueren"] as Array)[door]
	return d["pos"] + (d["richtung"] as Vector3) * ARRIVE + Vector3(0, 0.3, 0)


func show_shell(on: bool) -> void:
	shell_shown = on
	if _shell_node != null:
		_shell_node.visible = on
	_open_house()


## From inside one looks out through the windows, so the house hides nothing. From outside only
## the interior shows, through open doors: its parts are drawn, whatever the house hides.
func _open_house() -> void:
	var inside := shell_shown or not _walk_in
	if _walls != null:
		_walls.visible = inside
	if model != null and inside:
		HouseOccluder.open(self, transform * model.bounds)
	else:
		HouseOccluder.close(self)
	HouseOccluder.never_hide(self)


## Shows or hides the apartment ceiling (off in the Sims-style furnishing editor).
func set_ceiling_visible(on: bool) -> void:
	if _ceiling_node != null:
		_ceiling_node.visible = on
		_walls.visible = on and (shell_shown or not _walk_in)  # the editor looks in through them


func floor_node() -> Node3D:
	return _floor_node


## Holds the ceiling of an apartment (null without a floor).
func ceiling_node() -> Node3D:
	return _ceiling_node


## Is [world_pos] in the interior's footprint (0.3 m inward margin), past any entrance porch?
func contains(world_pos: Vector3) -> bool:
	if model == null or at_entrance(world_pos):
		return WindTurbine.carries(world_pos)
	var p := to_local(world_pos)
	if bool(model.entry.get("hof", false)) and InteriorRooms.outdoors(model.rooms(), p):
		return false
	var b := model.inside.grow(-0.3)
	var flat := p.x > b.position.x and p.x < b.end.x and p.z > b.position.z and p.z < b.end.z
	return flat or WindTurbine.carries(world_pos)


## The figure is at [param world_pos] now: the nearest lights go on. Whether it is inside.
func follow(world_pos: Vector3) -> bool:
	if is_instance_valid(_picker):
		_picker.figure = to_local(world_pos)
	return contains(world_pos)


## Direction of door [door] outward (model local, xz).
func door_outward(door := 0) -> Vector3:
	return ((model.entry["tueren"] as Array)[door] as Dictionary)["richtung"]


## Center of door [door] (model local, floor).
func door_point(door := 0) -> Vector3:
	return ((model.entry["tueren"] as Array)[door] as Dictionary)["pos"]


## Index of the elevator whose cabin [local_pos] is in, otherwise -1.
func lift_at(local_pos: Vector3) -> int:
	for i: int in lifts.size():
		if lifts[i].contains(local_pos):
			return i
	return -1


## Center of elevator cabin [index] on the current floor.
func lift_point(index: int) -> Vector3:
	return Vector3(model.lifts[index].x, floor_y(current_floor), model.lifts[index].z)


func lift_count() -> int:
	return model.lifts.size() if model != null else 0


## Put the cabins (built once) on the floor of the current floor level.
func _place_lifts() -> void:
	if not model.hoist.is_empty():
		if lifts.is_empty():
			var hoist := InteriorHoist.new()
			hoist.name = "Aufzug1"
			hoist.set_up(model.key, model.hoist, str(model.entry.get("art", "")))
			lifts.append(hoist)
			add_child(hoist)
		return
	if lifts.is_empty():
		for i: int in model.lifts.size():
			var lift := InteriorLift.new()
			lift.name = "Aufzug%d" % (i + 1)
			lift.build(
				model.lift_parts,
				model.lift_facing[i],
				model.floors,
				home_key,
				str(model.entry.get("art", ""))
			)
			add_child(lift)
			lifts.append(lift)
	for i: int in lifts.size():
		var l := model.lifts[i]
		lifts[i].position = Vector3(l.x, floor_y(current_floor) - 0.05, l.z)
		lifts[i].panel.set_state(current_floor, lifts[i].panel.target_floor())


## Cabin floor per elevator on this floor (we don't build the cabins themselves;
## without a slab the shaft would be a hole).
func _add_lift_floors(body: StaticBody3D) -> void:
	if not model.hoist.is_empty():  # its cabin has a floor of its own
		return
	for l: Vector3 in model.lifts:
		var plate := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 0.1, 1.5)
		plate.shape = box
		plate.position = Vector3(l.x, floor_y(current_floor) - 0.1, l.z)
		body.add_child(plate)


## Lights of the floor, by whether it is [param furnished]; where it has many, only
## those around the figure are lit.
func _add_lights(list: Array, furnished: bool) -> void:
	var chosen: Array[OmniLight3D] = []
	var boxes: Array[AABB] = []
	for l: Dictionary in list:
		var light := _light(l)
		light.light_energy *= InteriorLights.share(l, furnished)
		_floor_node.add_child(light)
		if l.has(InteriorLights.ROOM):
			chosen.append(light)
			boxes.append(l[InteriorLights.ROOM])
	var most := InteriorLights.most(list)
	_picker = InteriorLightPicker.hang(chosen, boxes, most, _floor_node)


static func _light(l: Dictionary) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = l["pos"]
	light.light_color = l["farbe"]
	light.light_energy = float(l["energie"])
	light.omni_range = float(l["weite"])
	light.omni_attenuation = 1.0
	HallLights.join(light, l)
	WorksBoard.join(light, l)
	return light
