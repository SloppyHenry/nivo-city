class_name TreeSnow
extends Node
## Snow on the soft-voxel trees: each tree model exists in four snow stages
## (`<tree>_s0` none, `_s1` a little, `_s2` caps, `_s3` heavy). The weather's
## snow cover (global shader parameter `weather`, y = 0..1) picks the stage and
## this node swaps the meshes of all tree stacks under its parent when it changes.
## Stacks (trees, bushes, flowers, grass) are found by their node names
## ("<group>_<model>_s<n>_<x>_<z>[_fern|...]").

## Lower snow cover bound of stages 1..3.
const THRESHOLDS: Array[float] = [0.15, 0.4, 0.7]
## Seconds between looks at the weather (snow settles slowly).
const INTERVAL := 2.0

var stage := 0
var _wait := 0.0
var _rx := RegEx.create_from_string(
	"^(baeume|buesche|blumen|gras)_(.+)_s(\\d)_-?\\d+_-?\\d+(_[a-z]+)?$"
)


## Snow stage 0..3 for a snow cover of 0..1.
static func stage_for(cover: float) -> int:
	var s := 0
	for t: float in THRESHOLDS:
		if cover >= t:
			s += 1
	return s


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = INTERVAL
	var w: Variant = RenderingServer.global_shader_parameter_get(&"weather")
	var cover := (w as Vector4).y if w is Vector4 else 0.0
	var s := stage_for(cover)
	if s != stage:
		apply(s)


## Swaps every tree stack below the parent to stage [param to].
func apply(to: int) -> void:
	stage = to
	var city := get_parent()
	if city == null:
		return
	for n: Node in city.get_children():
		var mmi := n as MultiMeshInstance3D
		if mmi == null:
			continue
		var m := _rx.search(String(mmi.name))
		if m == null:
			continue
		var key := "%s/%s_s%d" % [m.get_string(1), m.get_string(2), to]
		if not BuildingAssets.exists(key):
			continue
		var part := m.get_string(4)
		var far := part == BuildingBatch.FERN or part == BuildingBatch.SCHATTEN
		mmi.multimesh.mesh = BuildingAssets.far_mesh(key) if far else BuildingAssets.near_mesh(key)
