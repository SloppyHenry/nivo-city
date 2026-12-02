class_name InteriorRoom
extends Node3D
## Ein betretener Innenraum (GI.5): baut immer nur eine Etage aus `_innen` und
## `_aussen` des Gebäude-GLB (Wohnungen: das ganze Modell), mit Kollision aus
## den Voxel-Meshes und dem Licht dieser Etage. Liegt am Ort des Gebäudes;
## Koordinaten der Kinder sind Modell-lokal.

signal floor_built(floor_index: int, stats: Dictionary)

## Füll-Licht je Raum, damit unbeleuchtete Ecken nicht schwarz sind.
const FILL_ENERGY := 0.4
const FILL_RANGE := 7.0
const MAX_LIGHTS := 8
## GLB-Lichter tragen Blender-Watt (Energie ~3000, Reichweite 4096 m): Farbe bleibt, Stärke wird normiert.
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 6.0
## Abstand des Ankunftspunkts hinter der Tür (m) und Fangradius am Aufzug.
const ARRIVE := 1.2
const LIFT_RADIUS := 1.2

var key := ""
var floors := 1
var floor_height := 3.0
var current_floor := -1
## Letzte Messung: {"ms", "dreiecke", "lichter", "formen"}.
var stats: Dictionary = {}

var _entry: Dictionary = {}
var _inner: Array[ArrayMesh] = []
var _lights: Array[OmniLight3D] = []
var _rooms: Array = []
var _lifts: Array[Vector3] = []
var _floor_node: Node3D = null


## Lädt das Modell [model_key] mit dem Katalogeintrag [entry]; false ohne GLB.
func setup(model_key: String, entry: Dictionary) -> bool:
	var scene := load(BuildingAssets.path(model_key)) as PackedScene
	if scene == null:
		return false
	key = model_key
	_entry = entry
	var root := scene.instantiate() as Node3D
	_read_meta(root)
	_read_meshes(root)
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var light := (node as OmniLight3D).duplicate() as OmniLight3D
		light.transform = _local_xf(root, node as Node3D)
		_lights.append(light)
	root.free()
	return true


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	for light: OmniLight3D in _lights:
		light.free()
	_lights.clear()


## Baut Etage [index] neu (die alte fällt weg) und meldet die Messung.
func build_floor(index: int) -> void:
	var t0 := Time.get_ticks_usec()
	index = clampi(index, 0, floors - 1)
	if _floor_node != null:
		_floor_node.queue_free()
	_floor_node = Node3D.new()
	_floor_node.name = "Etage%d" % index
	add_child(_floor_node)
	current_floor = index
	var y0 := index * floor_height
	var y1 := y0 + floor_height if floors > 1 else 1000.0
	var tris := 0
	var body := StaticBody3D.new()
	body.name = "Kollision"
	_floor_node.add_child(body)
	for mesh: ArrayMesh in _inner:
		var part := mesh if floors == 1 else InteriorMesh.slice(mesh, y0, y1)
		if part.get_surface_count() == 0:
			continue
		tris += InteriorMesh.triangle_count(part)
		var mi := MeshInstance3D.new()
		mi.mesh = part
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_floor_node.add_child(mi)
		var shape := CollisionShape3D.new()
		shape.shape = part.create_trimesh_shape()
		body.add_child(shape)
	_add_lift_floors(body)
	var lit := _add_lights(y0, y1)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	stats = {"ms": ms, "dreiecke": tris, "lichter": lit, "formen": body.get_child_count()}
	floor_built.emit(index, stats)


## Boden-Höhe der Etage [index] (Modell-lokal).
func floor_y(index: int) -> float:
	return index * floor_height + 0.3


## Ankunftspunkt innen hinter Tür [door] auf der aktuellen Etage.
func arrival(door := 0) -> Vector3:
	var d: Dictionary = (_entry["tueren"] as Array)[door]
	var p: Vector3 = d["pos"] - (d["richtung"] as Vector3) * ARRIVE
	return Vector3(p.x, floor_y(maxi(current_floor, 0)), p.z)


## Punkt vor Tür [door] draußen (Etage 0).
func exit_point(door := 0) -> Vector3:
	var d: Dictionary = (_entry["tueren"] as Array)[door]
	return d["pos"] + (d["richtung"] as Vector3) * ARRIVE + Vector3(0, 0.3, 0)


func door_count() -> int:
	return (_entry["tueren"] as Array).size()


## Index des Aufzugs nahe [local_pos] (xz), sonst -1.
func lift_at(local_pos: Vector3) -> int:
	for i: int in _lifts.size():
		var l := _lifts[i]
		if Vector2(l.x - local_pos.x, l.z - local_pos.z).length() <= LIFT_RADIUS:
			return i
	return -1


## Mitte der Aufzugskabine [index] auf der aktuellen Etage.
func lift_point(index: int) -> Vector3:
	var l := _lifts[index]
	return Vector3(l.x, floor_y(current_floor), l.z)


func lift_count() -> int:
	return _lifts.size()


## Kabinenboden je Aufzug auf dieser Etage (die Kabinen selbst bauen wir nicht,
## ohne Platte wäre der Schacht ein Loch).
func _add_lift_floors(body: StaticBody3D) -> void:
	for l: Vector3 in _lifts:
		var plate := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 0.1, 1.5)
		plate.shape = box
		plate.position = Vector3(l.x, floor_y(current_floor) - 0.1, l.z)
		body.add_child(plate)


func _read_meta(root: Node) -> void:
	var ex := GlbMeta.extras(root)
	floor_height = float(ex.get("etagenhoehe_m", 3.0))
	floors = 1 if bool(_entry.get("ganz", false)) else maxi(int(ex.get("etagen", 1)), 1)
	var rooms: Variant = _json(ex, "raeume")
	_rooms = rooms as Array if rooms is Array else []
	if _rooms.is_empty():  # Wohnungen: ein Raum über das ganze Modell
		var box := AABB(
			Vector3.ZERO, Vector3(float(ex.get("breite_m", 4.0)), 0, float(ex.get("tiefe_m", 4.0)))
		)
		var hx := box.size.x * 0.5
		var hz := box.size.z * 0.5
		_rooms = [{"etage": 0, "x": [-hx, hx], "y": [-hz, hz], "boden_z": 0.05}]
	var lifts: Variant = _json(ex, "aufzuege")
	if lifts is Array:
		for l: Variant in lifts:
			var d := l as Dictionary
			_lifts.append(Vector3(float(d.get("x", 0.0)), 0.0, -float(d.get("y", 0.0))))


func _read_meshes(root: Node) -> void:
	var inner := InteriorMesh.part(root, InteriorMesh.INNEN)
	if inner == null:
		_inner = InteriorMesh.all_meshes(root)
		return
	_inner.append(inner)
	var outer := InteriorMesh.part(root, InteriorMesh.AUSSEN)
	if outer != null:
		_inner.append(outer)


## Lichter aus dem GLB im Höhenband (höchstens MAX_LIGHTS) plus Füll-Licht je Raum.
func _add_lights(y0: float, y1: float) -> int:
	var n := 0
	for light: OmniLight3D in _lights:
		var y := light.position.y
		if y < y0 or y > y1 or n >= MAX_LIGHTS:
			continue
		var copy := light.duplicate() as OmniLight3D
		copy.shadow_enabled = false
		copy.light_energy = LIGHT_ENERGY
		copy.omni_range = LIGHT_RANGE
		copy.omni_attenuation = 1.0
		_floor_node.add_child(copy)
		n += 1
	for r: Variant in _rooms:
		var room := r as Dictionary
		if int(room.get("etage", 0)) != current_floor and floors > 1:
			continue
		_floor_node.add_child(_fill_light(room))
		n += 1
	return n


func _fill_light(room: Dictionary) -> OmniLight3D:
	var xs: Array = room.get("x", [0.0, 0.0])
	var ys: Array = room.get("y", [0.0, 0.0])
	var fill := OmniLight3D.new()
	fill.name = "Fuelllicht"
	fill.light_color = NeonPalette.LAMP_WARM
	fill.light_energy = FILL_ENERGY
	fill.omni_range = FILL_RANGE
	var cx := (float(xs[0]) + float(xs[1])) * 0.5
	var cy := (float(ys[0]) + float(ys[1])) * 0.5
	fill.position = Vector3(cx, float(room.get("boden_z", 0.25)) + 2.0, -cy)
	return fill


static func _json(ex: Dictionary, field: String) -> Variant:
	var raw: Variant = ex.get(field, "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw
	return JSON.parse_string(raw as String)


## Transform von [node] relativ zu [root] (ohne Baum: Kette der Eltern).
static func _local_xf(root: Node3D, node: Node3D) -> Transform3D:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
