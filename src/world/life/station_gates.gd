class_name StationGates
extends Node3D
## The gates of buildings with bays: each one goes up while its own car is on the way out or
## in (Rust `gate_open`, the same for host and guest, from what is shown) and shuts again.
## Behind an open gate the hall is drawn, which the city otherwise leaves out.

## Gates and halls are shown up to this far (m), like the near stage of such a building.
const SHOW_M := 170.0
## Opening speed (share of the lift per second).
const SPEED := 0.45
## Height left of a gate that is all the way up (share).
const ROLLED := 0.06

## Model key -> [method _parts]; the traffic is built anew after every street change.
static var _known: Dictionary[String, Dictionary] = {}

var _traffic: VehicleTraffic = null
## Per bay with a gate: {bay, car: Vehicle or null, node, shut: Transform3D, lift, open, hall}.
var _gates: Array[Dictionary] = []


## Shows the gates of [param sites], whose bays [param traffic] knows already.
func setup(traffic: VehicleTraffic, sites: Array[GlbPlacement]) -> void:
	_traffic = traffic
	var cars := {}
	for v: Vehicle in traffic.vehicles:
		if StationCars.is_bay_car(v):
			cars[TrafficFeed.car_id(v)] = v
	var parts := {}
	var halls := {}
	var bays: Array = traffic.sim.call(&"stations")
	for k: int in bays.size():
		var bay: Dictionary = bays[k]
		var site: GlbPlacement = sites[int(bay["building"])]
		var key := site.group + "/" + site.model
		if not parts.has(key):
			parts[key] = _parts(key)
		var part: Dictionary = (parts[key] as Dictionary).get("_" + str(bay["gate"]), {})
		if part.is_empty():
			continue
		if not halls.has(site):
			halls[site] = _add_mesh(parts[key]["halle"] as Mesh, site.transform)
			(halls[site] as MeshInstance3D).visible = false
		var shut := site.transform * (part["xf"] as Transform3D)
		var node := _add_mesh(part["mesh"] as Mesh, shut)
		var body := _body(part["mesh"] as Mesh)
		body.transform = shut
		add_child(body)
		var gate := {"bay": k, "car": cars.get(int(bay["car"])), "node": node, "shut": shut}
		gate["number"] = int(bay["car"])
		gate.merge({"body": body, "top": (part["mesh"] as Mesh).get_aabb().end.y})
		gate.merge({"lift": float(bay["lift"]), "open": 0.0, "hall": halls[site]})
		_gates.append(gate)


## The car [param number] was away with a player and is back as [param car].
func car_back(number: int, car: Vehicle) -> void:
	for g: Dictionary in _gates:
		if int(g["number"]) == number:
			g["car"] = car


func _process(delta: float) -> void:
	var flags := CarSignals.of(_traffic).flags
	var halls := {}
	for g: Dictionary in _gates:
		var open: float = move_toward(g["open"], float(_wanted(g, flags)), SPEED * delta)
		var hall := g["hall"] as MeshInstance3D
		halls[hall] = bool(halls.get(hall, false)) or open > 0.0
		if is_equal_approx(open, g["open"]):
			continue
		g["open"] = open
		var shut: Transform3D = g["shut"]
		var share := smoothstep(0.0, 1.0, open)
		(g["node"] as MeshInstance3D).transform = shut * _rolled(float(g["top"]), share)
		var up := Vector3.UP * float(g["lift"]) * share
		(g["body"] as Node3D).transform = Transform3D(shut.basis, shut.origin + up)
	for hall: MeshInstance3D in halls:
		hall.visible = halls[hall]


## Share (0 to 1) every gate is open, in the order of the bays (tests).
func shares() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for g: Dictionary in _gates:
		out.append(float(g["open"]))
	return out


func _wanted(g: Dictionary, flags: PackedByteArray) -> bool:
	var car: Variant = g["car"]
	if not is_instance_valid(car):
		return false
	var v := car as Vehicle
	var i := (v.driver as NativeDriver).index
	if i < 0:
		return false
	var siren := i < flags.size() and flags[i] & TrafficCodec.SIREN != 0
	return _traffic.sim.call(&"gate_open", g["bay"], Vector2(v.position.x, v.position.z), siren)


## The gate rolls up under its upper edge [param top], so nothing sticks out of the front.
static func _rolled(top: float, share: float) -> Transform3D:
	var left := lerpf(1.0, ROLLED, share)
	return Transform3D(Basis.from_scale(Vector3(1.0, left, 1.0)), Vector3.UP * top * (1.0 - left))


func _add_mesh(mesh: Mesh, at: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = at
	mi.visibility_range_end = SHOW_M
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Keeps figures inside while the gate is shut.
static func _body(mesh: Mesh) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	var box := BoxShape3D.new()
	box.size = mesh.get_aabb().size
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position = mesh.get_aabb().get_center()
	body.add_child(shape)
	return body


## Gates by name ending ({mesh, xf}) and the hall ("halle") of model [param key].
static func _parts(key: String) -> Dictionary:
	if _known.has(key):
		return _known[key]
	var out := {"halle": null}
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	out["halle"] = InteriorMesh.part(root, InteriorMesh.INNEN)
	var names := StationCars.gate_names(key)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for ending: String in names:
			if String(mi.name).ends_with(ending) and mi.mesh != null:
				out[ending] = {"mesh": mi.mesh, "xf": GlbFlattener._relative(mi, root)}
	root.free()
	_known[key] = out
	return out
