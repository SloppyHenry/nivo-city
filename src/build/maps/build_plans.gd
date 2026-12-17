class_name BuildPlans
extends RefCounted
## Build mode 2D plans (large and mini), split out of [BuildMode].
## The large plan opens with Tab, the small one fills the foldable overview card of the
## dock ([member BuildDock.minimap], key U).

var big: BuildPlan
var mini: BuildPlan


func setup(map: MapData, layer: CanvasLayer, cam: BuildCamera, card: Control) -> void:
	big = _make(map, layer, cam, false)
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	big.visible = false
	mini = _make(map, card, cam, true)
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


func _make(map: MapData, parent: Node, cam: BuildCamera, is_mini: bool) -> BuildPlan:
	var p := BuildPlan.new()
	p.setup(map, is_mini)
	p.plan_clicked.connect(func(w: Vector2) -> void: cam.fly_to(w))
	parent.add_child(p)
	return p
