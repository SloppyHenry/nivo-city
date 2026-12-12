class_name BuildPlans
extends RefCounted
## Build mode 2D plans (large and mini), split out of [BuildMode].
## The large plan opens with Tab, the small one sits in the top left.

const MINI_SIZE := Vector2(110.0, 60.0)

var big: BuildPlan
var mini: BuildPlan


func setup(map: MapData, layer: CanvasLayer, cam: BuildCamera) -> void:
	big = _make(map, layer, cam, false)
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	big.visible = false
	mini = _make(map, layer, cam, true)
	mini.custom_minimum_size = MINI_SIZE
	mini.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	mini.offset_left = 12.0
	mini.offset_top = 35.0
	mini.offset_right = 12.0 + MINI_SIZE.x
	mini.offset_bottom = 35.0 + MINI_SIZE.y
	sync(cam)


## Swaps the large and the small plan.
func toggle() -> void:
	big.visible = not big.visible
	mini.visible = not big.visible


## Updates the camera view in both plans.
func sync(cam: BuildCamera) -> void:
	for p: BuildPlan in [big, mini]:
		if p != null:
			p.set_camera(cam.target, cam.yaw, cam.height)


func _make(map: MapData, layer: CanvasLayer, cam: BuildCamera, is_mini: bool) -> BuildPlan:
	var p := BuildPlan.new()
	p.setup(map, is_mini)
	p.plan_clicked.connect(func(w: Vector2) -> void: cam.fly_to(w))
	layer.add_child(p)
	return p
