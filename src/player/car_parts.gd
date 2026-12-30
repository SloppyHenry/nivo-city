class_name CarParts
extends RefCounted
## Mounts body parts of a build plan (spoiler, bumpers, hood, fenders, lamps, boot …) on a
## loaded [PlayerCarModel]. Every tunable car has its own set, made in the Blender pipeline from
## the same shape as its body: `assets/models/fahrzeuge/tuning/<vehicle>.glb` holds one mesh per
## part id in the car's frame, `<vehicle>.json` says which slot and which joint (hood, boot lid,
## door) it belongs to (tools/tuning/uebernehmen.py). Rims are [CarRims].

const DIR := "res://assets/models/fahrzeuge/tuning/"
## Plan fields that hold a body part id.
const SLOTS: Array[String] = [
	"spoiler",
	"bumper_vorn",
	"bumper_hinten",
	"schweller",
	"dachhutze",
	"haube",
	"kotfluegel",
	"ruecklicht",
	"kofferraum",
]
## Materials of the parts that follow the plan: paint and underglow colour.
const PAINT := "MAT_CarPaint"
const GLOW := "MAT_Glow"
## Light strips of a stereo: they follow the beat ([method pulse]).
const STEREO_GLOW := "MAT_Glow_Anlage"
## Role of the loudspeaker cones among the pieces of a part.
const CONE := "membran"
## Neon strips of the parts glow in this strength and keep little own colour, so they stay
## cyan or pink instead of white.
const NEON: Array[String] = [GLOW, "vx_neon_22e7ff", "vx_neon_ff2fd0"]
const NEON_ENERGY := 0.95
const NEON_ALBEDO := 0.35

## Vehicle type -> fit data and -> part meshes by node name (loaded on first use).
static var _fits: Dictionary = {}
static var _sets: Dictionary = {}
## Imported neon material -> its calmer copy.
static var _neon: Dictionary = {}

## Paint of the body, shared by the painted parts (set by [CarLook]); null = own colour.
var paint: StandardMaterial3D = null
## Called with every newly mounted mesh.
var mounted: Callable = Callable()

## Weak, see [CarLook].
var _model: PlayerCarModel:
	get:
		return _model_ref.get_ref() as PlayerCarModel
	set(value):
		_model_ref = weakref(value)
var _model_ref: WeakRef = weakref(null)
var _fit: Dictionary = {}
var _glow: StandardMaterial3D = null
var _glow_base := Color.WHITE
var _strips: StandardMaterial3D = null
## Cones of the mounted stereo: [node, its place, way out (m)].
var _cones: Array = []
## Slot -> part id, the mounted nodes and the factory nodes hidden by them.
var _shown: Dictionary = {}
var _nodes: Dictionary = {}
var _hidden: Dictionary = {}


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


## The meshes in scene [param path] by node name; {} without the file.
static func meshes_of(path: String) -> Dictionary:
	if not _sets.has(path):
		var found := {}
		var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
		if packed != null:
			var root := packed.instantiate()
			for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
				found[String(mi.name)] = mi.mesh
			root.free()
		_sets[path] = found
	return _sets[path]


func setup(model: PlayerCarModel) -> void:
	_model = model
	_fit = fit_of(model.model.typ)


## Mounts what [param plan] asks for and removes what it no longer does.
func apply(plan: Dictionary) -> void:
	for slot: String in SLOTS:
		var id := str(plan.get(slot, ""))
		if _shown.get(slot, "") != id:
			_unmount(slot)
			if (_fit.get("teile", {}) as Dictionary).has(id):
				_mount(slot, id)
			_shown[slot] = id
	var wish := str(plan.get("unterboden", ""))
	for glow: StandardMaterial3D in [_glow, _strips]:
		if glow != null:
			glow.emission = Color(wish) if not wish.is_empty() else _glow_base
			glow.albedo_color = glow.emission.darkened(1.0 - NEON_ALBEDO)


## The stereo at a moment of the music: [param out] 0 = cones at rest, 1 = all the way out.
func pulse(out: float, gentle: bool) -> void:
	for cone: Array in _cones:
		(cone[0] as Node3D).position = (cone[1] as Vector3) + (cone[2] as Vector3) * out
	if _strips != null:
		_strips.emission_energy_multiplier = NEON_ENERGY * (1.0 + (0.2 if gentle else 1.2) * out)


## Frees the parts of [param slot] and shows what they covered again.
func _unmount(slot: String) -> void:
	for node: Node3D in _nodes.get(slot, []):
		node.get_parent().remove_child(node)
		node.queue_free()
	_nodes.erase(slot)
	_cones = _cones.filter(func(c: Array) -> bool: return not c[0].is_queued_for_deletion())
	for node: Node3D in _hidden.get(slot, []):
		node.visible = true
	_hidden.erase(slot)


func _mount(slot: String, id: String) -> void:
	var fit: Dictionary = _fit["teile"][id]
	var nodes: Array[Node3D] = []
	var pieces: Array = [{"knoten": id, "an": fit.get("an", ""), "gelenk": fit.get("gelenk")}]
	pieces.append_array(fit.get("glieder", []))
	for piece: Dictionary in pieces:
		var node := _piece(piece)
		if node != null:
			nodes.append(node)
			if str(piece.get("rolle", "")) == CONE:
				var way := vec(piece.get("achse")).normalized() * float(piece.get("hub_m", 0.0))
				_cones.append([node, node.position, way])
	_nodes[slot] = nodes
	var hidden: Array[Node3D] = []
	for name: Variant in fit.get("ausblenden", []):
		var node := _model.scene.find_child(str(name), true, false) as Node3D
		if node != null and node.visible:
			node.visible = false
			hidden.append(node)
	_hidden[slot] = hidden


## One mesh of the set at its joint `an` (its pivot is `gelenk`), or fixed to the body.
func _piece(piece: Dictionary) -> MeshInstance3D:
	var name := str(piece["knoten"])
	var mesh: Mesh = meshes_of(DIR + str(_fit.get("satz", ""))).get(name)
	if mesh == null:
		return null
	var joint := _model.scene
	var pivot := Vector3.ZERO
	if not str(piece.get("an", "")).is_empty():
		joint = _model.scene.find_child(str(piece["an"]), true, false) as Node3D
		pivot = vec(piece.get("gelenk"))
	if joint == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Tuning_" + name
	mi.mesh = mesh
	mi.position = -pivot
	for s: int in mesh.get_surface_count():
		_dress(mi, s)
	joint.add_child(mi)
	if mounted.is_valid():
		mounted.call(mi)
	return mi


## Painted surfaces share the body's paint, glowing ones the underglow colour.
func _dress(mi: MeshInstance3D, s: int) -> void:
	var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
	if mat == null:
		return
	if mat.resource_name.begins_with(PAINT) and paint != null:
		mi.set_surface_override_material(s, paint)
	elif mat.resource_name.begins_with(STEREO_GLOW):
		if _strips == null:
			_strips = _calm(mat).duplicate() as StandardMaterial3D
			_glow_base = mat.albedo_color if _glow == null else _glow_base
		mi.set_surface_override_material(s, _strips)
	elif mat.resource_name.begins_with(GLOW):
		if _glow == null:
			_glow = _calm(mat).duplicate() as StandardMaterial3D
			_glow_base = mat.albedo_color
		mi.set_surface_override_material(s, _glow)
	elif mat.resource_name in NEON:
		mi.set_surface_override_material(s, _calm(mat))


static func _calm(mat: StandardMaterial3D) -> StandardMaterial3D:
	if not _neon.has(mat):
		var copy := mat.duplicate() as StandardMaterial3D
		copy.emission = mat.albedo_color
		copy.emission_energy_multiplier = NEON_ENERGY
		copy.albedo_color = mat.albedo_color.darkened(1.0 - NEON_ALBEDO)
		_neon[mat] = copy
	return _neon[mat]


static func vec(a: Variant) -> Vector3:
	var v: Array = a if a is Array else [0, 0, 0]
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
