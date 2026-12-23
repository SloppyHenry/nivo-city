class_name SnowCapSwitch
extends RefCounted
## Hides every snow cap ([SnowCaps]) while no snow lies. The shaders collapse and discard the caps
## below 3 % cover anyway, but the engine would still cull, sort and draw thousands of them.
## Switching is spread over frames, so the first flakes do not cost a hitch.

const GROUP := &"snow_caps"
## Snow cover at which the caps come back and at which they go; below 0.03 nothing of them shows
## (snow_cap.gdshaderinc).
const SHOW_AT := 0.025
const HIDE_AT := 0.02
## Caps switched per frame.
const PER_FRAME := 250

## Whether new caps start visible. Without a weather view (tools, tests) they always do.
static var shown := true

var _todo: Array = []


## Registers [param cap] under the switch.
static func add(cap: Node3D) -> void:
	cap.add_to_group(GROUP)
	_show(cap, shown)


## Follows the snow cover [param cover] (0..1), called every frame; [param all] returns the
## caps of [constant GROUP].
func update(cover: float, all: Callable) -> void:
	var want := cover > (HIDE_AT if shown else SHOW_AT)
	if want != shown:
		shown = want
		_todo = all.call()
	for _i: int in mini(PER_FRAME, _todo.size()):
		var cap: Variant = _todo.pop_back()
		if is_instance_valid(cap):
			_show(cap as Node3D, shown)


static func _show(cap: Node3D, on: bool) -> void:
	cap.visible = on
	if cap is SnowCarCap:
		(cap as SnowCarCap).rest(not on)
