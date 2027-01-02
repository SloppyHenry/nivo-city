class_name V2CitizenBody
extends Node3D
## NivopixelV2 (Smooth/Quaternius) visual representation of a city citizen built from
## a [CitizenProfile], with VisibilityFade and Walk/Idle/SitDown animation playback.

const HEADS: Array[String] = [
	"crt", "tv", "handy", "rund", "laptop", "tablet", "konsole", "terminal", "uhr"
]
const OUTFITS_M: Array[String] = ["casual_m", "casual2_m", "casual3_m", "classy_m", "worker_m"]
const OUTFITS_F: Array[String] = ["casual_f", "casual2_f", "casual3_f", "classy_f", "worker_f"]
const WALK_PACE: float = 1.45
## Share (%) of citizens without another accessory who carry an umbrella.
const UMBRELLA_SHARE := 55
## Rain at which the first and the last umbrellas open.
const UMBRELLA_RAIN := Vector2(0.08, 0.45)

## Path -> [PackedScene]; without it every citizen would read its models from disk again.
static var _scenes := {}
var _player: AnimationPlayer
var _current_clip: String = ""
var _gesture: V2GestureModifier
var _guitar: BuskerGuitar
## Way of dodging shown right now ([CitizenReact]) and the time (s) its clip still runs.
var _dodge: int = 0
var _dodge_left: float = 0.0
## Monitor head with the face ([MonitorFace]).
var _head: MeshInstance3D
## Phase of the blinking (above 0 to 1), different per person.
var _blink := 0.5
## Opened umbrella (only shown in rain) and the rain at which this citizen opens it.
var _umbrella: UmbrellaProp
var _opens_at := 2.0
## Clip in the water, and what this citizen can lose there.
var _wet := &""
var _loose := CitizenLoose.new()


## Builds the 3D citizen mesh, head, hair/hat and optional accessory from [param profile].
func setup(profile: CitizenProfile) -> void:
	var h: int = _profile_hash(profile)
	var outfit := _pick_outfit(profile, h) if profile.outfit.is_empty() else profile.outfit
	var body_path := V2Mapping.resolve("koerper/koerper_%s.glb" % outfit)
	var body := _spawn(body_path)
	if body == null:
		return
	add_child(body)
	var colors := _colors(profile, h)
	V2Materials.apply_body_colors(body, colors, outfit)
	var sk := body.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player != null:
		_install_anims(body_path)
		_play("Idle")
	if sk != null:
		_gesture = V2GestureModifier.new()
		sk.add_child(_gesture)
		var arm_scale: float = _arm_scale(sk)
		_attach_head(sk, arm_scale, profile, colors, h)
		_attach_accessory(sk, arm_scale, profile, colors)
	_apply_fade(self)


## Drives Walk vs Idle based on whether the citizen is moving.
func animate(delta: float, moved: float, walking: bool) -> void:
	if _umbrella != null:
		_umbrella.open_in(0.0 if _wet else WeatherView.rain_now, _opens_at, self)
	if _player == null or _wet:
		return
	_dodge_left = maxf(_dodge_left - delta, 0.0)
	if _current_clip == "SitDown" or _dodge_left > 0.0:
		return
	if walking:
		_play("Walk")
		var speed := moved / delta if delta > 0.0 else WALK_PACE
		_player.speed_scale = clampf(speed / WALK_PACE, 0.5, 2.0)
	else:
		_play("Idle")
		_player.speed_scale = 1.0


## Switches to seated pose when sitting on a bench.
func pose_at(pose: int) -> void:
	if _player == null or _wet:
		return
	if _gesture != null:
		var gestures := [CitizenBody.TALK, CitizenBody.EAT, CitizenBody.LOOK]
		_gesture.gesture = pose if pose in gestures else 0
	if pose == CitizenBody.SIT:
		_play("SitDown")
		_player.speed_scale = 1.0
	elif _current_clip == "SitDown":
		_play("Idle")


## Reaction gestures and head turn ([CitizenReact]).
func react(code: int, turn: float) -> void:
	if _gesture != null:
		_gesture.react = code
		_gesture.head_turn = CitizenReact.head_turn(code, turn)
	rotation.z = CitizenReact.lean(code, float(get_instance_id() % 7))
	_guitar = BuskerGuitar.show_on(self, _guitar, code == CitizenReact.PLAY)
	if code == _dodge:
		return
	_dodge = code
	if _player == null or not CitizenReact.DODGE_CLIPS.has(code):
		_dodge_left = 0.0
		return
	var clip: Array = CitizenReact.DODGE_CLIPS[code]
	_dodge_left = clip[2]
	_current_clip = ""
	_play(clip[0])
	_player.speed_scale = clip[1]


## Clip in the water at playback speed [param pace]; empty = on land again.
func swim(clip: StringName, pace: float) -> void:
	if _player == null or (clip == _wet and not clip):
		return
	_wet = clip
	_play(String(clip) if clip else "Idle")
	_player.speed_scale = pace


## What is not fixed to the body stays in the water.
func let_go(owner: Node3D) -> void:
	_loose.let_go(owner, _umbrella)


func _play(clip: String) -> void:
	if _current_clip == clip or not _player.has_animation(clip):
		return
	_current_clip = clip
	_player.play(clip, 0.2)


func _install_anims(path: String) -> void:
	var lib := V2Rig._cached_library(path, _player)
	if _player.has_animation_library(""):
		_player.remove_animation_library("")
	_player.add_animation_library("", lib)


func _attach_head(
	sk: Skeleton3D, arm_scale: float, profile: CitizenProfile, colors: Dictionary, h: int
) -> void:
	var att := BoneAttachment3D.new()
	att.bone_name = "Head"
	sk.add_child(att)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE / arm_scale
	att.add_child(holder)
	var gehaeuse: String = HEADS[posmod(h, HEADS.size())]
	var head := _spawn(V2Mapping.head_glb(gehaeuse))
	if head != null:
		holder.add_child(head)
		V2Materials.apply_head_colors(head, colors)
		_head = head.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		_blink = float(posmod(h >> 12, 100) + 1) / 101.0
		show_face("neutral")
	var anchor := V2Mapping.head_anchor(gehaeuse)
	var hair_id := CitizenLoose.hair_id(profile)
	var hat_id := CitizenLoose.hat_id(profile)
	var top_y: float = float(anchor["top_z"])
	var hair_path := V2Mapping.hair_glb_for(gehaeuse, hair_id, hat_id)
	_mount_top(holder, hair_path, top_y, Vector3.ONE, colors)
	var hat_path := V2Mapping.hat_glb(hat_id, gehaeuse)
	var tailored := hat_path.get_file().begins_with("hut_%s_" % V2Mapping.head_key(gehaeuse))
	var hat_scale: float = 1.0 if tailored else float(anchor["hat_scale"])
	var hat := _mount_top(holder, hat_path, top_y, Vector3.ONE * hat_scale, colors)
	if hat_id != "kopfhoerer":
		_loose.add(hat, Flotsam.Kind.HAT)


func _mount_top(
	holder: Node3D, path: String, top_y: float, part_scale: Vector3, colors: Dictionary
) -> Node3D:
	var node := _spawn(path)
	if node == null:
		return null
	node.position = Vector3(0.0, top_y, 0.0)
	node.scale = part_scale
	holder.add_child(node)
	V2Materials.apply_headwear_colors(node, colors)
	return node


func _attach_accessory(
	sk: Skeleton3D, arm_scale: float, profile: CitizenProfile, _colors: Dictionary
) -> void:
	var h := _profile_hash(profile)
	_opens_at = opens_at(profile)
	if _opens_at <= 1.0:
		var hand := BoneAttachment3D.new()
		hand.bone_name = V2Mapping.bone_name("RightHand")
		sk.add_child(hand)
		_umbrella = UmbrellaProp.new(h / 10000)
		_umbrella.hand = hand
		_umbrella.visible = false
		add_child(_umbrella)
	elif profile.accessory == CitizenProfile.Accessory.PHONE:
		_loose.add(_hold(sk, arm_scale, "handy"), Flotsam.Kind.PHONE)


## Rain (0 to 1) at which [param profile] opens an umbrella; 2 without one. The crowd sim
## knows it too ([NativeCrowd]): without an umbrella people hurry and take shelter.
static func opens_at(profile: CitizenProfile) -> float:
	var h := _profile_hash(profile)
	var none := profile.accessory == CitizenProfile.Accessory.NONE
	if profile.accessory != CitizenProfile.Accessory.UMBRELLA:
		if not none or h % 100 >= UMBRELLA_SHARE:
			return 2.0
	return lerpf(UMBRELLA_RAIN.x, UMBRELLA_RAIN.y, float((h / 100) % 100) / 99.0)


## Shows expression [param cell] of [constant MonitorFace.CELLS]. The shader blinks on its own,
## so a pedestrian's face costs nothing per frame; [param blink] off for symbols without eyes.
func show_face(cell: String, blink: bool = true) -> void:
	if _head != null:
		MonitorFace.show_cell(_head, cell, _blink if blink else 0.0)


## Puts accessory [param acc_id] in the hand; returns its holder or null.
func _hold(sk: Skeleton3D, arm_scale: float, acc_id: String) -> Node3D:
	var entry := V2Mapping.accessory_entry(acc_id)
	if entry.is_empty():
		return null
	var node := _spawn(str(entry["glb"]))
	if node == null:
		return null
	var att := BoneAttachment3D.new()
	att.bone_name = V2Mapping.bone_name(str(entry["bone"]))
	sk.add_child(att)
	var holder := Node3D.new()
	holder.scale = Vector3.ONE / arm_scale
	holder.rotation.z = PI
	holder.add_child(node)
	att.add_child(holder)
	return holder


static func _colors(profile: CitizenProfile, h: int) -> Dictionary:
	var cases := AvatarColors.CASES
	var neons := NeonPalette.NEON_COLORS
	return {
		"haut": profile.skin_tone,
		"oberteil": profile.top_color,
		"unterteil": profile.bottom_color,
		"jacke": profile.jacket_color if profile.has_jacket else profile.top_color.darkened(0.2),
		"schuhe": NeonPalette.NIGHT_SKY,
		"haar": profile.hair_color,
		"kopfbedeckung": profile.hat_color if profile.hat else profile.hair_color,
		"gehaeuse": cases[posmod(h >> 4, cases.size())],
		"gesicht": neons[posmod(h >> 8, neons.size())],
	}


static func _pick_outfit(profile: CitizenProfile, h: int) -> String:
	var fem := profile.presentation == CitizenProfile.Presentation.FEMININE
	if profile.presentation == CitizenProfile.Presentation.ANDROGYNOUS:
		fem = (h & 1) == 1
	var list := OUTFITS_F if fem else OUTFITS_M
	return list[posmod(h >> 2, list.size())]


static func _profile_hash(p: CitizenProfile) -> int:
	return (
		(
			"%s_%s_%s_%d_%d"
			% [
				p.skin_tone.to_html(),
				p.top_color.to_html(),
				p.bottom_color.to_html(),
				p.hair_style,
				p.presentation
			]
		)
		. hash()
	)


static func _arm_scale(sk: Skeleton3D) -> float:
	if sk.get_parent() is Node3D and (sk.get_parent() as Node3D).scale.x > 0.01:
		return (sk.get_parent() as Node3D).scale.x
	return 0.58


static func _spawn(path: String) -> Node3D:
	if not _scenes.has(path):
		_scenes[path] = null if path.is_empty() else load(path) as PackedScene
	var packed: PackedScene = _scenes[path]
	return packed.instantiate() as Node3D if packed != null else null


static func _apply_fade(root: Node) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		VisibilityFade.apply(
			n as MeshInstance3D, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE
		)
