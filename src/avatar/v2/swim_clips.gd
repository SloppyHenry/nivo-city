@tool
class_name SwimClips
extends RefCounted
## Swimming and diving clips of the NivopixelV2 figures: GLBs on the base body, their tracks
## rewritten to the skeleton path of the body that gets them ([V2Rig]).

const GLBS: Array[String] = [
	"res://assets/models/nivopixelv2/clips/schwimmclips.glb",
	"res://assets/models/nivopixelv2/clips/tauchclips.glb",
	"res://assets/models/nivopixelv2/clips/sturzclips.glb",
	"res://assets/models/nivopixelv2/clips/schwimmstile.glb",
]
## Strokes at the surface: calm crawl, fast crawl, breaststroke, wide kicks with fins.
const CRAWL := &"Crawl_Calm"
const SPRINT := &"Crawl_Sport"
const BREAST := &"Swim_Breast"
const FINS := &"Swim_Fins"
const TREAD := &"Swim_Tread"
const DIVE := &"Dive_Swim"
const DOWN := &"Dive_Down"
const UP := &"Dive_Up"
const CLIMB := &"Climb_Out"
const WADE := &"Wade_Walk"
const FALL := &"Fall_Flail"
const HEADER := &"Fall_Header"
const SCOOTER_DIVE := &"Scooter_Dive"
const SCOOTER_SURFACE := &"Scooter_Surface"
const SCOOTER_IDLE := &"Scooter_Idle"
const LAMP_DIVE := &"Lamp_Dive"
## Where hands and feet hit the water in a clip: share of its length, metres to the left and
## ahead of the hips, strength 0..1 ([signal WaterOccupants.stroked]).
const STROKES := {
	CRAWL:
	[
		Vector4(0.97, 0.24, 1.05, 1.0),
		Vector4(0.47, -0.24, 1.05, 1.0),
		Vector4(0.2, 0.1, -0.85, 0.3),
		Vector4(0.7, -0.1, -0.85, 0.3)
	],
	SPRINT:
	[
		Vector4(0.97, 0.24, 1.05, 1.0),
		Vector4(0.47, -0.24, 1.05, 1.0),
		Vector4(0.13, 0.1, -0.85, 0.6),
		Vector4(0.3, -0.1, -0.85, 0.5),
		Vector4(0.63, 0.1, -0.85, 0.6),
		Vector4(0.8, -0.1, -0.85, 0.5)
	],
	BREAST:
	[Vector4(0.4, 0.5, 0.6, 0.55), Vector4(0.42, -0.5, 0.6, 0.55), Vector4(0.74, 0.0, -0.85, 0.6)],
	FINS: [Vector4(0.2, 0.14, -1.0, 0.85), Vector4(0.7, -0.14, -1.0, 0.85)],
}
const LOOPS: Array[StringName] = [
	CRAWL,
	SPRINT,
	BREAST,
	FINS,
	TREAD,
	DIVE,
	WADE,
	SCOOTER_DIVE,
	SCOOTER_SURFACE,
	SCOOTER_IDLE,
	LAMP_DIVE,
	FALL
]
const ONCE: Array[StringName] = [DOWN, UP, CLIMB, HEADER]
## Clips of a swimming figure: fins on the feet, lamp or scooter in the hands ([DiveGear]).
const WITH_GEAR: Array[StringName] = [
	CRAWL,
	SPRINT,
	BREAST,
	FINS,
	TREAD,
	DIVE,
	DOWN,
	UP,
	SCOOTER_DIVE,
	SCOOTER_SURFACE,
	SCOOTER_IDLE,
	LAMP_DIVE
]

static var _source: AnimationLibrary


## Adds all clips to [param lib], the library of the body played by [param ap].
static func add_to(lib: AnimationLibrary, ap: AnimationPlayer) -> void:
	var src := _library()
	var root := ap.get_node_or_null(ap.root_node)
	var skeleton := root.find_child("Skeleton3D", true, false) if root != null else null
	if src == null or skeleton == null:
		return
	var path := String(root.get_path_to(skeleton))
	for n: StringName in LOOPS + ONCE:
		if not src.has_animation(n) or lib.has_animation(n):
			continue
		var clip := src.get_animation(n).duplicate(true) as Animation
		clip.loop_mode = Animation.LOOP_LINEAR if LOOPS.has(n) else Animation.LOOP_NONE
		for i: int in clip.get_track_count():
			var bone := clip.track_get_path(i).get_concatenated_subnames()
			clip.track_set_path(i, NodePath(path + ":" + bone))
		lib.add_animation(n, clip)


static func _library() -> AnimationLibrary:
	if _source != null:
		return _source
	var all := AnimationLibrary.new()
	for file: String in GLBS:
		var packed := load(file) as PackedScene
		if packed == null:
			return null
		var scene := packed.instantiate()
		var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var lib := ap.get_animation_library("") if ap != null else AnimationLibrary.new()
		for n: StringName in lib.get_animation_list():
			if LOOPS.has(n) or ONCE.has(n):
				all.add_animation(n, lib.get_animation(n))
		scene.free()
	_source = all
	return _source
