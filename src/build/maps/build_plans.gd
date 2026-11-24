class_name BuildPlans
extends RefCounted
## 2D-Pläne des Bau-Modus (groß und mini), aus [BuildMode] ausgelagert.
## Der große Plan wird per Tab geöffnet, der kleine liegt oben links.

const MINI_SIZE := Vector2(150.0, 100.0)

var big: BuildPlan
var mini: BuildPlan


func setup(map: MapData, layer: CanvasLayer, cam: BuildCamera) -> void:
	big = _make(map, layer, cam, false)
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	big.visible = false
	mini = _make(map, layer, cam, true)
	mini.custom_minimum_size = MINI_SIZE
	mini.size = MINI_SIZE
	mini.position = Vector2(6.0, 6.0)
	sync(cam)


## Großen und kleinen Plan gegeneinander eintauschen.
func toggle() -> void:
	big.visible = not big.visible
	mini.visible = not big.visible


## Kameraausschnitt in beiden Plänen nachziehen.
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
