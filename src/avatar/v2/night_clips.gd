@tool
class_name NightClips
extends RefCounted
## Bar, club and stage clips of the NivopixelV2 figures (one GLB on the base body). A figure
## gets a clip only when it needs it ([method ensure]); the tracks are rewritten to its own
## skeleton path. In the library the clips carry [constant PREFIX], as some share their name
## with the everyday clips.

const GLB := "res://assets/models/nivopixelv2/clips/nachtclips.glb"
## Clips of people at work.
const WORK_GLB := "res://assets/models/nivopixelv2/clips/arbeitsclips.glb"
const PREFIX := "nacht_"

static var _source: AnimationLibrary


## Name of [param clip] (as in the model data, e.g. "zapfen-loop") in the figure's library.
static func library_name(clip: String) -> StringName:
	return StringName(PREFIX + clip.trim_suffix("-loop"))


## Whether the GLB has [param clip].
static func knows(clip: String) -> bool:
	var src := library()
	return src != null and src.has_animation(clip.trim_suffix("-loop"))


## Makes [param clip] playable on [param ap]; its library name, empty if there is none.
static func ensure(ap: AnimationPlayer, clip: String) -> StringName:
	var as_name := library_name(clip)
	if ap.has_animation(as_name):
		return as_name
	var root := ap.get_node_or_null(ap.root_node)
	var skeleton := root.find_child("Skeleton3D", true, false) if root != null else null
	if skeleton == null or not knows(clip) or not ap.has_animation_library(&""):
		return &""
	var copy := library().get_animation(clip.trim_suffix("-loop")).duplicate(true) as Animation
	var endless := clip.ends_with("-loop")
	copy.loop_mode = Animation.LOOP_LINEAR if endless else Animation.LOOP_NONE
	var path := String(root.get_path_to(skeleton))
	for i: int in copy.get_track_count():
		var bone := copy.track_get_path(i).get_concatenated_subnames()
		copy.track_set_path(i, NodePath(path + ":" + bone))
	ap.get_animation_library(&"").add_animation(as_name, copy)
	return as_name


static func library() -> AnimationLibrary:
	if _source != null:
		return _source
	for file: String in [GLB, WORK_GLB]:
		var packed := load(file) as PackedScene
		if packed == null:
			continue
		var scene := packed.instantiate()
		var ap := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap != null:
			if _source == null:
				_source = AnimationLibrary.new()
			var clips := ap.get_animation_library("")
			for clip: StringName in clips.get_animation_list():
				_source.add_animation(clip, clips.get_animation(clip))
		scene.free()
	return _source
