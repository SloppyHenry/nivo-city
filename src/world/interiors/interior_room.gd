class_name InteriorRoom
extends Node3D
## Ein sichtbarer Innenraum (GI.5/GI.7): hängt fertige Etagendaten aus
## [InteriorModel] an Nodes (Meshes, Kollision, Licht). Schwere Arbeit
## (Schnitt, Trimesh) liegt im [InteriorLoader]; hier nur Hauptthread-Arbeit.
## Liegt am Ort des Gebäudes, Kinder sind Modell-lokal.

signal floor_shown(floor_index: int, stats: Dictionary)

## Abstand des Ankunftspunkts hinter der Tür (m).
const ARRIVE := 1.2

var model: InteriorModel = null
var current_floor := -1
## Letzte Anzeige: {"ms" (Anhängen), "bau_ms" (Thread), "dreiecke", "lichter", "formen"}.
var stats: Dictionary = {}

var lifts: Array[InteriorLift] = []
## Aufzüge bekommen die Taste W (Eingang zu den Wohnungen); vor der ersten Etage setzen.
var home_key := false
## Etagen-Hülle zeigen (Figur ist drin, Stadt-Hülle aus).
var shell_shown := false
var _shell_node: Node3D = null
var _floor_node: Node3D = null


## Zeigt [data] (aus [method InteriorModel.floor_data]) von [m]; die alte Etage fällt weg.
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
	for shape: Shape3D in data["formen"]:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	_add_lift_floors(body)
	for l: Dictionary in data["lichter"]:
		_floor_node.add_child(_light(l))
	add_child(_floor_node)
	_place_lifts()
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


## Ankunftspunkt innen hinter Tür [door] auf der aktuellen Etage.
func arrival(door := 0) -> Vector3:
	var d: Dictionary = (model.entry["tueren"] as Array)[door]
	var p: Vector3 = d["pos"] - (d["richtung"] as Vector3) * ARRIVE
	return Vector3(p.x, floor_y(maxi(current_floor, 0)), p.z)


## Punkt vor Tür [door] draußen (Etage 0).
func exit_point(door := 0) -> Vector3:
	var d: Dictionary = (model.entry["tueren"] as Array)[door]
	return d["pos"] + (d["richtung"] as Vector3) * ARRIVE + Vector3(0, 0.3, 0)


func show_shell(on: bool) -> void:
	shell_shown = on
	if _shell_node != null:
		_shell_node.visible = on


## Steht der Weltpunkt [world_pos] im Grundriss des Innenraums (mit 0,3 m Rand nach innen)?
func contains(world_pos: Vector3) -> bool:
	if model == null:
		return false
	var p := to_local(world_pos)
	var b := model.bounds.grow(-0.3)
	return p.x > b.position.x and p.x < b.end.x and p.z > b.position.z and p.z < b.end.z


## Richtung von Tür [door] nach außen (Modell-lokal, xz).
func door_outward(door := 0) -> Vector3:
	return ((model.entry["tueren"] as Array)[door] as Dictionary)["richtung"]


## Türmitte [door] (Modell-lokal, Boden).
func door_point(door := 0) -> Vector3:
	return ((model.entry["tueren"] as Array)[door] as Dictionary)["pos"]


## Index des Aufzugs, in dessen Kabine [local_pos] steht, sonst -1.
func lift_at(local_pos: Vector3) -> int:
	for i: int in lifts.size():
		if lifts[i].contains(local_pos):
			return i
	return -1


## Mitte der Aufzugskabine [index] auf der aktuellen Etage.
func lift_point(index: int) -> Vector3:
	var l := model.lifts[index]
	return Vector3(l.x, floor_y(current_floor), l.z)


func lift_count() -> int:
	return model.lifts.size() if model != null else 0


## Kabinen (einmal gebaut) auf den Boden der aktuellen Etage stellen.
func _place_lifts() -> void:
	if lifts.is_empty():
		for i: int in model.lifts.size():
			var lift := InteriorLift.new()
			lift.name = "Aufzug%d" % (i + 1)
			lift.build(
				model.lift_cab, model.lift_door, model.lift_facing[i], model.floors, home_key
			)
			add_child(lift)
			lifts.append(lift)
	for i: int in lifts.size():
		var l := model.lifts[i]
		lifts[i].position = Vector3(l.x, floor_y(current_floor) - 0.05, l.z)
		lifts[i].panel.set_state(current_floor, lifts[i].panel.target_floor())


## Kabinenboden je Aufzug auf dieser Etage (die Kabinen selbst bauen wir nicht,
## ohne Platte wäre der Schacht ein Loch).
func _add_lift_floors(body: StaticBody3D) -> void:
	for l: Vector3 in model.lifts:
		var plate := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 0.1, 1.5)
		plate.shape = box
		plate.position = Vector3(l.x, floor_y(current_floor) - 0.1, l.z)
		body.add_child(plate)


static func _light(l: Dictionary) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = l["pos"]
	light.light_color = l["farbe"]
	light.light_energy = float(l["energie"])
	light.omni_range = float(l["weite"])
	light.omni_attenuation = 1.0
	light.shadow_enabled = false
	return light
