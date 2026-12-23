@tool
class_name V2Rig
extends Node3D
## Modular NivopixelV2 (Smooth/Quaternius) avatar rig: headless animated body GLB,
## BoneAttachment3D monitor head, hair/headwear positioned via koepfe_anker.json,
## and bone-attached accessories.

const LOOP_CLIPS: Array[String] = ["Idle", "Walk", "Run", "Walk_Carry", "Run_Carry"]
## Voxel clip name -> Quaternius clip name so AvatarMotion works identically in both styles.
const CLIP_ALIASES: Dictionary = {
	"stehen": "Idle",
	"gehen": "Walk",
	"rennen": "Run",
	"springen": "Jump",
	"jubeln": "Victory",
	"nicken": "Victory",
	"umschauen": "Idle",
	"warten": "Idle",
	"sitzen": "SitDown",
	"hinsetzen": "SitDown",
	"aufstehen": "StandUp",
	"ko_fallen": "Death",
	"enttaeuscht": "Defeat",
	"tragen": "Walk_Carry",
	"fegen": "Walk",
	"haende_hoch": "Victory",
	"schwimmen": "Swim_Crawl",
}

static var _anim_cache: Dictionary = {}

var skeleton: Skeleton3D
var player: AnimationPlayer
var look: LookModifier
## Monitor head; [MonitorFace] draws on its "bildschirm" surface. Null without a head.
var head_mesh: MeshInstance3D

var _body_path: String = ""
var _body_scene: Node3D
var _head_holder: Node3D
var _attachments: Dictionary = {}
var _acc_nodes: Array[Node] = []
var _arm_scale: float = 0.58
var _headphones: bool = false

## Total height (feet to top of the monitor head) of the default form at size 1.0 (m, measured).
const BASE_HEIGHT_M := 1.70
## Tallest avatar of any form and size: fits interior doors (2.10 m) and street doors (2.25 m).
const MAX_HEIGHT_M := 1.95


## Scale for [param cfg]: body form times size, shrunk evenly so no avatar is taller than
## [constant MAX_HEIGHT_M].
static func scale_for(cfg: AvatarConfig) -> Vector3:
	var s := V2Mapping.form_scale(cfg.v2_form) * cfg.height
	var cap := MAX_HEIGHT_M / BASE_HEIGHT_M
	return s * (cap / s.y) if s.y > cap else s


## Total height of [param cfg] in metres (with the cap of [method scale_for]).
static func height_m(cfg: AvatarConfig) -> float:
	return BASE_HEIGHT_M * scale_for(cfg).y


## Rebuilds or updates body, head, hair/hat, accessories, colors and scale for [param cfg].
## Returns true if the body skeleton/player was recreated (so Avatar rebinds motion/phone).
func apply(cfg: AvatarConfig) -> bool:
	var wanted_body := V2Mapping.body_glb(cfg)
	var rebuilt_body := false
	if wanted_body != _body_path or _body_scene == null:
		_swap_body(wanted_body)
		rebuilt_body = true
	var outfit_id := V2Mapping.outfit_id_for(cfg)
	if _body_scene != null:
		V2Materials.apply_body(_body_scene, V2Jackets.colors_of(cfg), outfit_id)
	_apply_head(cfg)
	_apply_accessories(cfg)
	scale = scale_for(cfg)
	return rebuilt_body


## World position of a bone (accepts Voxel or Quaternius bone names).
func bone_position(bone: String) -> Vector3:
	if skeleton == null:
		return global_position if is_inside_tree() else position
	var idx := skeleton.find_bone(bone)
	if idx < 0:
		idx = skeleton.find_bone(V2Mapping.bone_name(bone))
	if idx < 0:
		return global_position if is_inside_tree() else position
	var origin: Vector3 = skeleton.get_bone_global_pose(idx).origin
	if skeleton.is_inside_tree():
		return skeleton.global_transform * origin
	return origin * _arm_scale * scale


func _swap_body(path: String) -> void:
	_clear_body()
	_body_path = path
	var packed := load(path) as PackedScene
	if packed == null:
		return
	_body_scene = packed.instantiate() as Node3D
	_body_scene.name = "Body"
	add_child(_body_scene)
	skeleton = _body_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	player = _body_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_arm_scale = _read_arm_scale()
	if skeleton != null:
		look = LookModifier.new()
		look.name = "Look"
		skeleton.add_child(look)
		_setup_head_attachment()
	if player != null:
		_install_animations(path)


func _clear_body() -> void:
	_attachments.clear()
	_acc_nodes.clear()
	_head_holder = null
	head_mesh = null
	look = null
	skeleton = null
	player = null
	if _body_scene != null:
		remove_child(_body_scene)
		_body_scene.queue_free()
		_body_scene = null


func _read_arm_scale() -> float:
	if skeleton != null and skeleton.get_parent() is Node3D:
		var s: float = (skeleton.get_parent() as Node3D).scale.x
		if s > 0.01:
			return s
	return 0.58


func _setup_head_attachment() -> void:
	var att := _attachment("Head")
	_head_holder = Node3D.new()
	_head_holder.name = "HeadHolder"
	_head_holder.scale = Vector3.ONE / _arm_scale
	att.add_child(_head_holder)


func _attachment(bone: String) -> BoneAttachment3D:
	if _attachments.has(bone):
		return _attachments[bone] as BoneAttachment3D
	var att := BoneAttachment3D.new()
	att.name = "Attach_" + bone.replace(".", "_")
	att.bone_name = bone
	skeleton.add_child(att)
	_attachments[bone] = att
	return att


func _apply_head(cfg: AvatarConfig) -> void:
	head_mesh = null
	if _head_holder == null:
		return
	for c: Node in _head_holder.get_children():
		_head_holder.remove_child(c)
		c.queue_free()
	var gehaeuse: String = str(cfg.parts.get("kopf", "crt"))
	var head_node := _spawn_glb(V2Mapping.head_glb(gehaeuse), "HeadMesh")
	if head_node != null:
		_head_holder.add_child(head_node)
		V2Materials.apply_head(head_node, cfg.colors)
		head_mesh = head_node.find_child("*", true, false) as MeshInstance3D
		if head_mesh == null:
			for n: Node in head_node.find_children("*", "MeshInstance3D", true, false):
				head_mesh = n as MeshInstance3D
				break
	var top_y := float(V2Mapping.head_anchor(gehaeuse)["top_z"])
	var frisur: String = str(cfg.parts.get("frisur", "glatze"))
	var hut: String = str(cfg.parts.get("kopfbedeckung", "keine"))
	var hair_path := V2Mapping.hair_glb_for(gehaeuse, frisur, hut)
	_attach_head_part(hair_path, "Hair", top_y, Vector3.ONE, cfg.colors)
	_attach_hat(hut, "Hat", cfg)
	set_headphones(_headphones, cfg)


## Headphones besides the own headwear: the band runs over hair and flat hats, the cups sit at
## the sides of the head.
func set_headphones(on: bool, cfg: AvatarConfig) -> void:
	_headphones = on
	if _head_holder == null:
		return
	var old := _head_holder.get_node_or_null("Headphones")
	if old != null:
		_head_holder.remove_child(old)
		old.queue_free()
	if on and str(cfg.parts.get("kopfbedeckung", "")) != "kopfhoerer":
		_attach_hat("kopfhoerer", "Headphones", cfg)


func _attach_hat(hut: String, node_name: String, cfg: AvatarConfig) -> void:
	var gehaeuse: String = str(cfg.parts.get("kopf", "crt"))
	var anchor := V2Mapping.head_anchor(gehaeuse)
	var path := V2Mapping.hat_glb(hut, gehaeuse)
	var tailored := path.get_file().begins_with("hut_%s_" % V2Mapping.head_key(gehaeuse))
	var size := Vector3.ONE * (1.0 if tailored else float(anchor["hat_scale"]))
	var recolor := not V2Mapping.FIXED_COLOR_HATS.has(hut)
	_attach_head_part(path, node_name, float(anchor["top_z"]), size, cfg.colors, recolor)


func _attach_head_part(
	path: String, label: String, top_y: float, size: Vector3, colors: Dictionary, recolor := true
) -> void:
	var node := _spawn_glb(path, label)
	if node == null:
		return
	node.position = Vector3(0.0, top_y, 0.0)
	node.scale = size
	_head_holder.add_child(node)
	if recolor:
		V2Materials.apply_headwear(node, colors)


func _apply_accessories(cfg: AvatarConfig) -> void:
	for n: Node in _acc_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_acc_nodes.clear()
	if skeleton == null:
		return
	var anchor := V2Mapping.head_anchor(str(cfg.parts.get("kopf", "crt")))
	for acc: String in cfg.accessories:
		var entry := V2Mapping.accessory_entry(acc)
		if entry.is_empty():
			continue
		var node := _spawn_glb(str(entry["glb"]), "Acc_" + acc)
		if node == null:
			continue
		V2Materials.apply_accessory(node, cfg.colors)
		_mount_accessory(acc, str(entry["bone"]), node, anchor)


func _mount_accessory(acc: String, voxel_bone: String, node: Node3D, anchor: Dictionary) -> void:
	var bone := V2Mapping.bone_name(voxel_bone)
	if bone == "Head" and _head_holder != null:
		var top_y: float = float(anchor["top_z"])
		node.position.y = top_y if acc == "antenne" else top_y * 0.45
		_head_holder.add_child(node)
		_acc_nodes.append(node)
		return
	var att := _attachment(bone)
	var holder := Node3D.new()
	holder.name = "Holder_" + acc
	holder.scale = Vector3.ONE / _arm_scale
	if bone == "Fist.R" or bone == "Fist.L":
		holder.rotation.z = PI
	elif acc == "kuriertasche":
		node.position = Vector3(0.22, -0.08, 0.0)
	holder.add_child(node)
	att.add_child(holder)
	_acc_nodes.append(holder)


func _install_animations(path: String) -> void:
	var lib: AnimationLibrary = _cached_library(path, player)
	if player.has_animation_library(""):
		player.remove_animation_library("")
	player.add_animation_library("", lib)


static func _cached_library(path: String, ap: AnimationPlayer) -> AnimationLibrary:
	if _anim_cache.has(path):
		return _anim_cache[path] as AnimationLibrary
	var src: AnimationLibrary = ap.get_animation_library("")
	var lib := AnimationLibrary.new()
	if src != null:
		for n: StringName in src.get_animation_list():
			var anim := src.get_animation(n).duplicate(true) as Animation
			if LOOP_CLIPS.has(String(n)):
				anim.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(n, anim)
		SwimClips.add_to(lib, ap)
		for alias: String in CLIP_ALIASES:
			var target: String = CLIP_ALIASES[alias]
			if lib.has_animation(target) and not lib.has_animation(alias):
				lib.add_animation(alias, lib.get_animation(target))
	_anim_cache[path] = lib
	return lib


static func _spawn_glb(path: String, node_name: String) -> Node3D:
	if path.is_empty():
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	if node != null:
		node.name = node_name
	return node
