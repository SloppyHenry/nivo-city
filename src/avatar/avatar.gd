class_name Avatar
extends Node3D
## Zusammengesetzter Avatar: ein Grundskelett, je Teil ein MeshInstance3D mit gemeinsamer Skin.

signal rebuilt

const BASE_FILE := "kleid_00_tshirt"
const ANIM_FILE := "figur_00"
## Verzögerung der Knie in Gang-Clips (Anteil einer Periode) und Zahl der neuen Schlüssel.
const KNEE_DELAY := 0.625
const KNEE_KEYS := 24

static var catalog: AvatarCatalog
static var extractor: PartExtractor
static var palette: AvatarColors
static var _library: AnimationLibrary

var config: AvatarConfig
var skeleton: Skeleton3D
var player: AnimationPlayer
var face: MonitorFace
var motion: AvatarMotion
var _rig: Node3D
var _look: LookModifier
var _meshes: Dictionary = {}


static func ensure_shared() -> void:
	if catalog == null:
		catalog = AvatarCatalog.new()
		extractor = PartExtractor.new()
		palette = AvatarColors.new()


func _init() -> void:
	ensure_shared()
	var base: Dictionary = extractor.donor(BASE_FILE)
	_rig = Node3D.new()
	_rig.name = "Rig"
	_rig.transform = base["transform"]
	add_child(_rig)
	skeleton = PartExtractor.new_skeleton(BASE_FILE)
	skeleton.name = "Skeleton3D"
	_rig.add_child(skeleton)
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	add_child(player)
	player.root_node = player.get_path_to(_rig)
	player.add_animation_library("", _animations())
	face = MonitorFace.new()
	face.name = "Face"
	add_child(face)
	var look := LookModifier.new()
	look.name = "Look"
	skeleton.add_child(look)
	motion = AvatarMotion.new()
	motion.name = "Motion"
	add_child(motion)
	_look = look


func _ready() -> void:
	motion.setup(player, _look, face)


## Baut den Avatar (neu) aus [param cfg].
func apply(cfg: AvatarConfig) -> void:
	config = cfg
	var base: Dictionary = extractor.donor(BASE_FILE)
	var wanted: Dictionary = {}
	for slot: String in AvatarCatalog.PART_SLOTS:
		wanted[slot] = catalog.spec(slot, str(cfg.parts.get(slot, "")))
	var head_specs: Array[Dictionary] = catalog.head_specs(
		str(cfg.parts.get("kopf", "")),
		str(cfg.parts.get("frisur", "glatze")),
		str(cfg.parts.get("kopfbedeckung", "keine"))
	)
	for i: int in head_specs.size():
		wanted["kopfteil_%d" % i] = head_specs[i]
	for acc: String in cfg.accessories:
		wanted["acc_" + acc] = catalog.spec("accessoires", acc)
	for key: String in _meshes.keys():
		if not wanted.has(key):
			(_meshes[key] as Node).queue_free()
			_meshes.erase(key)
	for key: String in wanted:
		var spec: Dictionary = wanted[key]
		if spec.is_empty() or str(spec["file"]) == "":
			if _meshes.has(key):
				(_meshes[key] as Node).queue_free()
				_meshes.erase(key)
			continue
		_set_part(key, extractor.part(spec, base), base["skin"])
	_rig.scale = Vector3.ONE * cfg.height
	face.set_expression(cfg.expression)
	rebuilt.emit()


## Spielt die passende Reaktion auf eine Änderung in [param slot].
func react(slot: String) -> void:
	motion.react(slot)


## Höhe eines Bones in Weltkoordinaten (für Kamera und Reaktionen).
func bone_position(bone: String) -> Vector3:
	var i: int = skeleton.find_bone(bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin


func _set_part(key: String, mesh: ArrayMesh, skin: Skin) -> void:
	var mi: MeshInstance3D = _meshes.get(key)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = key
		skeleton.add_child(mi)
		mi.skeleton = mi.get_path_to(skeleton)
		_meshes[key] = mi
	mi.mesh = mesh
	mi.skin = skin
	for i: int in mesh.get_surface_count():
		mi.set_surface_override_material(
			i, palette.material(mesh.surface_get_name(i), config.colors)
		)
	if key == "kopf":
		face.attach(mi, AvatarColors.color_of("gesicht", int(config.colors.get("gesicht", 0))))


## Clips aus figur_00 (Blender-NLA), Pfade auf "Skeleton3D:Bone" umgeschrieben,
## Positionsspuren entfernt, weil die Figur andere Körpermaße hat.
static func _animations() -> AnimationLibrary:
	if _library:
		return _library
	_library = AnimationLibrary.new()
	var scene: Node = (load(AvatarCatalog.DIR + ANIM_FILE + ".glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	for n: StringName in ap.get_animation_list():
		var a: Animation = ap.get_animation(n).duplicate(true)
		for t: int in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				a.remove_track(t)
				continue
			var p := str(a.track_get_path(t))
			a.track_set_path(t, NodePath("Skeleton3D:" + p.get_slice(":", 1)))
		if str(n) in [AvatarMotion.WALK, AvatarMotion.RUN]:
			_retime_knees(a)
		_library.add_animation(n, a)
	scene.free()
	return _library


## In den Gang-Clips beugt sich das Knie zur falschen Zeit (Blender, B96): Der Fuß hebt sich
## hinter der Figur und schleift beim Vorschwingen, sie tappt auf der Stelle. Beide Knie-Spuren
## laufen deshalb um [constant KNEE_DELAY] einer Periode später.
static func _retime_knees(a: Animation) -> void:
	for bone: String in ["LeftLowerLeg", "RightLowerLeg"]:
		var path := NodePath("Skeleton3D:" + bone)
		var track := a.find_track(path, Animation.TYPE_ROTATION_3D)
		if track < 0:
			continue
		var values: Array[Quaternion] = []
		for i: int in KNEE_KEYS + 1:
			var at := fposmod(float(i) / KNEE_KEYS - KNEE_DELAY, 1.0) * a.length
			values.append(a.rotation_track_interpolate(track, at))
		for k: int in range(a.track_get_key_count(track) - 1, -1, -1):
			a.track_remove_key(track, k)
		for i: int in KNEE_KEYS + 1:
			a.rotation_track_insert_key(track, a.length * i / KNEE_KEYS, values[i])
