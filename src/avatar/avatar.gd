class_name Avatar
extends Node3D
## Composite avatar: one base skeleton, one MeshInstance3D per part with a shared skin.

signal rebuilt

const BASE_FILE := "kleid_00_tshirt"
## Rig with all 69 clips; figur_00 only has the first 30.
const ANIM_FILE := "kurier"
## Hip height of the clip figure at rest (≈ base body 0.681 m) and threshold for hip movement.
const HIPS_REST := 0.688
## Wheelchair clips (Blender: walking becomes pushing, jumps and sitting down are missing).
const WHEELCHAIR_FILE := "zub_13_rollstuhl"
const HIPS_MOVE := 0.05

static var catalog: AvatarCatalog
static var extractor: PartExtractor
static var palette: AvatarColors
static var _libraries: Dictionary = {}

var config: AvatarConfig
var skeleton: Skeleton3D
var player: AnimationPlayer
var face: MonitorFace
var motion: AvatarMotion
var phone: AvatarPhone
var gear: JobGear
## Optional fixed style (`SettingsOptions.FigureStyle`); -1 follows Settings.data.graphics.figure_style.
var style_override: int = -1
var _rig: Node3D
var _voxel_skeleton: Skeleton3D
var _voxel_player: AnimationPlayer
var _look: LookModifier
var _meshes: Dictionary = {}
var _v2_rig: V2Rig
var _applied_style: int = SettingsOptions.FigureStyle.VOXEL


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
	_voxel_skeleton = skeleton
	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	add_child(player)
	player.root_node = player.get_path_to(_rig)
	player.add_animation_library("", _animations())
	_voxel_player = player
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
	phone = AvatarPhone.new()
	phone.name = "Phone"
	add_child(phone)
	phone.setup(self, skeleton)
	gear = JobGear.new()
	gear.name = "JobGear"
	add_child(gear)
	gear.setup(self, skeleton)


func _ready() -> void:
	motion.setup(player, _active_look(), face)
	if not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)


## Currently effective figure style (override or Settings).
func active_style() -> SettingsOptions.FigureStyle:
	if style_override >= 0:
		return style_override as SettingsOptions.FigureStyle
	return Settings.data.graphics.figure_style


## Builds (or rebuilds) the avatar from [param cfg].
func apply(cfg: AvatarConfig) -> void:
	config = cfg
	var style := active_style()
	if style == SettingsOptions.FigureStyle.SMOOTH:
		_apply_smooth(cfg)
		return
	_apply_voxel(cfg)


func _apply_smooth(cfg: AvatarConfig) -> void:
	var switched := _applied_style != SettingsOptions.FigureStyle.SMOOTH
	_applied_style = SettingsOptions.FigureStyle.SMOOTH
	_rig.visible = false
	if _v2_rig == null:
		_v2_rig = V2Rig.new()
		_v2_rig.name = "V2Rig"
		add_child(_v2_rig)
	_v2_rig.visible = true
	var body_rebuilt := _v2_rig.apply(cfg)
	skeleton = _v2_rig.skeleton
	player = _v2_rig.player
	if switched or body_rebuilt:
		phone.rebind(skeleton)
		motion.setup(player, _v2_rig.look, face)
	if _v2_rig.head_mesh != null:
		face.attach(
			_v2_rig.head_mesh,
			AvatarColors.color_of("gesicht", int(cfg.colors.get("gesicht", 0)))
		)
	face.set_expression(cfg.expression)
	rebuilt.emit()


func _apply_voxel(cfg: AvatarConfig) -> void:
	var switched := _applied_style != SettingsOptions.FigureStyle.VOXEL
	_applied_style = SettingsOptions.FigureStyle.VOXEL
	if _v2_rig != null:
		_v2_rig.visible = false
	_rig.visible = true
	if switched:
		skeleton = _voxel_skeleton
		player = _voxel_player
		phone.rebind(skeleton)
		motion.setup(player, _look, face)
	var base: Dictionary = extractor.donor(BASE_FILE)
	var wanted: Dictionary = _wanted_voxel_parts(cfg, base)
	for key: String in _meshes.keys():
		if not wanted.has(key):
			(_meshes[key] as Node).queue_free()
			_meshes.erase(key)
	var built: Dictionary = {}
	for key: String in wanted:
		var spec: Dictionary = wanted[key]
		if spec.is_empty() or str(spec["file"]) == "":
			if _meshes.has(key):
				(_meshes[key] as Node).queue_free()
				_meshes.erase(key)
			continue
		built[key] = extractor.part(spec, base)
	built = PartLayers.resolve(cfg.parts, built)
	for key: String in built:
		_set_part(key, built[key], base["skin"])
	_rig.scale = Vector3.ONE * cfg.height
	_use_clips(cfg)
	face.set_expression(cfg.expression)
	rebuilt.emit()


func _wanted_voxel_parts(cfg: AvatarConfig, base: Dictionary) -> Dictionary:
	var wanted: Dictionary = {}
	for slot: String in AvatarCatalog.PART_SLOTS:
		wanted[slot] = catalog.spec(slot, str(cfg.parts.get(slot, "")))
	var head_specs: Array[Dictionary] = catalog.head_specs(
		str(cfg.parts.get("kopf", "")),
		str(cfg.parts.get("frisur", "glatze")),
		str(cfg.parts.get("kopfbedeckung", "keine"))
	)
	var fit: Array = _head_box(wanted["kopf"], base)
	for i: int in head_specs.size():
		if not fit.is_empty():
			head_specs[i]["fit"] = fit
		wanted["kopfteil_%d" % i] = head_specs[i]
	for acc: String in cfg.accessories:
		wanted["acc_" + acc] = catalog.spec("accessoires", acc)
	return wanted


func _active_look() -> LookModifier:
	if _applied_style == SettingsOptions.FigureStyle.SMOOTH and _v2_rig != null:
		return _v2_rig.look
	return _look


func _on_settings_changed(section: StringName) -> void:
	if section != &"graphics" or style_override >= 0 or config == null:
		return
	if active_style() != _applied_style:
		apply(config)


## Head size of the monitor donor as [height, width] (empty without a head), for the head parts.
static func _head_box(spec: Dictionary, _base: Dictionary) -> Array:
	if spec.is_empty() or str(spec["file"]) == "":
		return []
	var size: Vector2 = PartExtractor.head_size(extractor.donor(str(spec["file"])))
	return [] if size.x <= 0.0 else [size.x, size.y]


## Plays the matching reaction to a change in [param slot].
func react(slot: String) -> void:
	motion.react(slot)


## Height of a bone in world coordinates (for camera and reactions).
func bone_position(bone: String) -> Vector3:
	if _applied_style == SettingsOptions.FigureStyle.SMOOTH and _v2_rig != null:
		return _v2_rig.bone_position(bone)
	var i: int = skeleton.find_bone(bone)
	var origin: Vector3 = skeleton.get_bone_global_pose(i).origin
	return skeleton.global_transform * origin if skeleton.is_inside_tree() else origin * _rig.scale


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


## Keeps the hip position track only if the hips rise or drop by more than [constant HIPS_MOVE]
## (sitting, lying, jumping); gaits go without.
static func _keeps_hips(a: Animation, t: int) -> bool:
	if a.track_get_type(t) != Animation.TYPE_POSITION_3D:
		return false
	if not str(a.track_get_path(t)).ends_with(":Hips"):
		return false
	var lo := INF
	var hi := -INF
	for k: int in a.track_get_key_count(t):
		var y: float = (a.track_get_key_value(t, k) as Vector3).y
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo > HIPS_MOVE or absf(lo - HIPS_REST) > HIPS_MOVE


## Clips from [param file] (Blender NLA), paths rewritten to "Skeleton3D:Bone",
## position tracks removed except for the hips (see [method _keeps_hips]).
## The wheelchair brings its own clips with the same names (pushing instead of walking).
static func _animations(file: String = ANIM_FILE) -> AnimationLibrary:
	if _libraries.has(file):
		return _libraries[file]
	var lib := AnimationLibrary.new()
	var scene: Node = (load(AvatarCatalog.DIR + file + ".glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	for n: StringName in ap.get_animation_list():
		var a: Animation = ap.get_animation(n).duplicate(true)
		for t: int in range(a.get_track_count() - 1, -1, -1):
			var p := str(a.track_get_path(t))
			if a.track_get_type(t) != Animation.TYPE_ROTATION_3D and not _keeps_hips(a, t):
				a.remove_track(t)
				continue
			a.track_set_path(t, NodePath("Skeleton3D:" + p.get_slice(":", 1)))
		if file == ANIM_FILE:
			GaitClips.apply(str(n), a)
		lib.add_animation(n, a)
	scene.free()
	_libraries[file] = lib
	return lib


## Swaps the clips when the wheelchair is added or removed.
func _use_clips(cfg: AvatarConfig) -> void:
	var file: String = WHEELCHAIR_FILE if cfg.accessories.has("rollstuhl") else ANIM_FILE
	if player.get_animation_library("") == _animations(file):
		return
	var current: String = player.current_animation
	player.remove_animation_library("")
	player.add_animation_library("", _animations(file))
	player.play(current if player.has_animation(current) else AvatarMotion.IDLE)
