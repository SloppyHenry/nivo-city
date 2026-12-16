class_name CarParts
extends RefCounted
## Mounts body parts of a build plan (spoiler, bumpers, side skirts, roof scoop, rims) on a
## loaded [PlayerCarModel]. Sockets and fits come precomputed from the Blender pipeline in
## `assets/models/fahrzeuge/tuning/<vehicle>.json` (tools/tuning/uebernehmen.py), so the game
## only hangs the part GLB at its socket and applies the stored transform.

const DIR := "res://assets/models/fahrzeuge/tuning/"
const PART_DIR := DIR + "teile/"
## Plan fields that hold a part id.
const SLOTS: Array[String] = [
	"spoiler", "bumper_vorn", "bumper_hinten", "schweller", "dachhutze", "felge"
]
## Paint materials of a part take the car's paint colour.
const PAINT_PREFIX := "MAT_CarPaint"

## Vehicle type -> fit data (loaded on first use).
static var _fits: Dictionary = {}

var _model: PlayerCarModel
var _fit: Dictionary = {}
## Slot -> part id and the mounted nodes.
var _shown: Dictionary = {}
var _nodes: Dictionary = {}
var _wheel_meshes: Array[Node3D] = []


## The fit data of vehicle [param typ]; {} if it can't be tuned.
static func fit_of(typ: StringName) -> Dictionary:
	if not _fits.has(typ):
		var path := DIR + str(typ) + ".json"
		var data: Variant = (
			JSON.parse_string(FileAccess.get_file_as_string(path))
			if FileAccess.file_exists(path)
			else null
		)
		_fits[typ] = data if data is Dictionary else {}
	return _fits[typ]


## Part ids of kind [param kinds] (`spoiler`, `bumper_vorn`, `felge` …) that fit [param typ].
static func parts_for(typ: StringName, kinds: Array[String]) -> Array[String]:
	var out: Array[String] = []
	var teile: Dictionary = fit_of(typ).get("teile", {})
	for id: String in teile:
		if str((teile[id] as Dictionary).get("kategorie", "")) in kinds:
			out.append(id)
	out.sort()
	return out


func setup(model: PlayerCarModel) -> void:
	_model = model
	_fit = fit_of(model.model.typ)
	for w: Node3D in model.wheels:
		for mi: Node in w.find_children("*", "MeshInstance3D", true, false):
			_wheel_meshes.append(mi as Node3D)


## Mounts what [param plan] asks for and removes what it no longer does.
func apply(plan: Dictionary) -> void:
	var paint := str(plan.get("lack", ""))
	for slot: String in SLOTS:
		var id := str(plan.get(slot, ""))
		if _shown.get(slot, "") == id:
			_tint(slot, paint)
			continue
		_unmount(slot)
		if not id.is_empty() and _fit.get("teile", {}).has(id):
			_mount(slot, id)
		_shown[slot] = id
		_tint(slot, paint)
	for mi: Node3D in _wheel_meshes:
		mi.visible = str(_shown.get("felge", "")).is_empty()


func _unmount(slot: String) -> void:
	for node: Node3D in _nodes.get(slot, []):
		node.queue_free()
	_nodes.erase(slot)
	if slot == "spoiler":
		_factory_spoiler(true)


func _mount(slot: String, id: String) -> void:
	var fit: Dictionary = _fit["teile"][id]
	var nodes: Array[Node3D] = []
	if slot == "felge":
		for i: int in _model.wheels.size():
			var part := _instance(id, fit)
			if part == null:
				return
			var right := _model.wheels[i].position.x > 0.0
			if right and fit.has("rotation_rechts"):
				part.quaternion = _quat(fit["rotation_rechts"]) * part.quaternion
			_model.wheels[i].add_child(part)
			nodes.append(part)
	else:
		var socket := _socket(str(fit.get("socket", "")))
		var part := _instance(id, fit) if socket != null else null
		if part == null:
			return
		socket.add_child(part)
		nodes.append(socket)
		if slot == "spoiler" and not (fit.get("ausblenden", []) as Array).is_empty():
			_factory_spoiler(false)
	_nodes[slot] = nodes


## A node at socket [param name] in the GLB's own space (child of the model scene).
func _socket(name: String) -> Node3D:
	var data: Dictionary = _fit.get("sockets", {}).get(name, {})
	if data.is_empty():
		return null
	var socket := Node3D.new()
	socket.name = name
	socket.position = _vec(data["position"])
	socket.quaternion = _quat(data["rotation"])
	_model.scene.add_child(socket)
	return socket


## The part scene with the stored fit; children like `Wing_Blade` get their own stretch.
func _instance(id: String, fit: Dictionary) -> Node3D:
	var res := load(PART_DIR + id + ".glb") as PackedScene
	if res == null:
		return null
	var part := res.instantiate() as Node3D
	part.position = _vec(fit.get("position", [0, 0, 0]))
	part.quaternion = _quat(fit.get("rotation", [0, 0, 0, 1]))
	part.scale = _vec(fit.get("skalierung", [1, 1, 1]))
	var kids: Dictionary = fit.get("kinder", {})
	for child: Node in part.find_children("*", "Node3D", true, false):
		for key: String in kids:
			if child.name.begins_with(key):
				(child as Node3D).scale *= _vec(kids[key].get("skalierung", [1, 1, 1]))
	return part


## Paint-coloured surfaces of the part in [param slot] take [param paint].
func _tint(slot: String, paint: String) -> void:
	if paint.is_empty():
		return
	for node: Node3D in _nodes.get(slot, []):
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			for s: int in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
				if mat == null or not mat.resource_name.begins_with(PAINT_PREFIX):
					continue
				var own := mi.get_surface_override_material(s) as StandardMaterial3D
				if own == null:
					own = mat.duplicate() as StandardMaterial3D
					mi.set_surface_override_material(s, own)
				own.albedo_color = Color(paint)


## The factory spoiler, once the game model carries it as its own part (`Spoiler_Rear`).
func _factory_spoiler(show: bool) -> void:
	var factory := _model.scene.find_child("Spoiler_Rear*", true, false) as Node3D
	if factory != null:
		factory.visible = show


static func _vec(a: Variant) -> Vector3:
	var v: Array = a if a is Array else [0, 0, 0]
	return Vector3(float(v[0]), float(v[1]), float(v[2]))


static func _quat(a: Variant) -> Quaternion:
	var v: Array = a if a is Array else [0, 0, 0, 1]
	return Quaternion(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
