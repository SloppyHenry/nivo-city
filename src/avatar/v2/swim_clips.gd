@tool
class_name SwimClips
extends RefCounted
## Swimming and diving clips of the NivopixelV2 figures: one GLB on the base body, its tracks
## rewritten to the skeleton path of the body that gets them ([V2Rig]).

const GLB := "res://assets/models/nivopixelv2/clips/schwimmclips.glb"
const CRAWL := &"Swim_Crawl"
const TREAD := &"Swim_Tread"
const DIVE := &"Dive_Swim"
const DOWN := &"Dive_Down"
const UP := &"Dive_Up"
const CLIMB := &"Climb_Out"
const WADE := &"Wade_Walk"
const LOOPS: Array[StringName] = [CRAWL, TREAD, DIVE, WADE]
const ONCE: Array[StringName] = [DOWN, UP, CLIMB]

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
	var packed := load(GLB) as PackedScene
	if packed == null:
		return null
	var scene := packed.instantiate()
	var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		_source = ap.get_animation_library("")
	scene.free()
	return _source
