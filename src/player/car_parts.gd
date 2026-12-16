class_name CarParts
extends RefCounted
## Mounts body parts of a build plan (spoiler, bumpers, side skirts, roof scoop, rims) on a
## loaded [PlayerCarModel]. The game model carries the `SOCKET_*` nodes; the fits come
## precomputed from the Blender pipeline in `assets/models/fahrzeuge/tuning/<vehicle>.json`
## (tools/tuning/uebernehmen.py), so the game only hangs the part GLB at its socket and applies
## the stored transform. Rims hang under the wheel nodes and roll and steer with them.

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
## Slot -> factory nodes hidden by its part; wheel -> its own mesh while a rim is on.
var _hidden: Dictionary = {}
var _wheel_meshes: Dictionary = {}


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


## Mounts what [param plan] asks for and removes what it no longer does.
func apply(plan: Dictionary) -> void:
	var paint := str(plan.get("lack", ""))
	for slot: String in SLOTS:
		var id := str(plan.get(slot, ""))
		if _shown.get(slot, "") != id:
			_unmount(slot)
			if not id.is_empty() and _fit.get("teile", {}).has(id):
				_mount(slot, id)
			_shown[slot] = id
		_tint(slot, paint)


## Frees the parts of [param slot] and shows what they covered again.
func _unmount(slot: String) -> void:
	for node: Node3D in _nodes.get(slot, []):
		node.queue_free()
	_nodes.erase(slot)
	for node: Node3D in _hidden.get(slot, []):
		node.visible = true
	_hidden.erase(slot)
	if slot == "felge":
		for wheel: MeshInstance3D in _wheel_meshes:
			wheel.mesh = _wheel_meshes[wheel]
		_wheel_meshes.clear()


func _mount(slot: String, id: String) -> void:
	var fit: Dictionary = _fit["teile"][id]
	var nodes: Array[Node3D] = []
	if slot == "felge":
		for s: Variant in fit.get("sockets", [fit.get("socket", "")]):
			var wheel := _factory(str(s).replace("SOCKET_Wheel_", "Wheel_Mesh_"))
			var rot: Variant = fit.get("rotation_rechts" if str(s).ends_with("R") else "rotation")
			var part := _instance(id, fit, rot) if wheel != null else null
			if part == null:
				continue
			wheel.add_child(part)
			nodes.append(part)
			if wheel is MeshInstance3D:  # only the own mesh: the rim is a child
				_wheel_meshes[wheel] = (wheel as MeshInstance3D).mesh
				(wheel as MeshInstance3D).mesh = null
	else:
		var socket := _model.scene.find_child(str(fit.get("socket", "")), true, false) as Node3D
		var part := _instance(id, fit, fit.get("rotation")) if socket != null else null
		if part == null:
			return
		socket.add_child(part)
		nodes.append(part)
	_nodes[slot] = nodes
	var hidden: Array[Node3D] = []
	for name: Variant in fit.get("ausblenden", []):
		var node := _factory(str(name))
		if node != null and node.visible:
			node.visible = false
			hidden.append(node)
	_hidden[slot] = hidden


## A factory node of the game model by its Blender name (`Wheel_Mesh_FL`, `Spoiler_Rear`),
## mapped by the root extra `tuning_knoten_json`.
func _factory(blender_name: String) -> Node3D:
	var names: Variant = GlbMeta.json_extra(_model.scene, &"tuning_knoten_json")
	var game := blender_name
	if names is Dictionary:
		game = str((names as Dictionary).get(blender_name, blender_name))
	return _model.scene.find_child(game, true, false) as Node3D


## The part scene with the stored fit and rotation [param rot]; child nodes such as
## `Wing_Blade` get their own transform from `kinder`.
func _instance(id: String, fit: Dictionary, rot: Variant) -> Node3D:
	var res := load(PART_DIR + id + ".glb") as PackedScene
	if res == null:
		return null
	var part := res.instantiate() as Node3D
	part.transform = _transform(fit, rot)
	var kids: Dictionary = fit.get("kinder", {})
	for child: Node in part.find_children("*", "Node3D", true, false):
		for key: String in kids:
			if child.name.begins_with(key):
				var kid: Dictionary = kids[key]
				(child as Node3D).transform = _transform(kid, kid.get("rotation"))
	return part


## Transform from `position`, quaternion [param rot] (x, y, z, w) and `skalierung`.
static func _transform(fit: Dictionary, rot: Variant) -> Transform3D:
	var basis := Basis(_quat(rot).normalized())
	basis = basis * Basis.from_scale(_vec(fit.get("skalierung", [1, 1, 1])))
	return Transform3D(basis, _vec(fit.get("position", [0, 0, 0])))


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


static func _vec(a: Variant) -> Vector3:
	var v: Array = a if a is Array else [0, 0, 0]
	return Vector3(float(v[0]), float(v[1]), float(v[2]))


static func _quat(a: Variant) -> Quaternion:
	var v: Array = a if a is Array else [0, 0, 0, 1]
	return Quaternion(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
