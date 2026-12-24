class_name MapHintBar
extends HintBar
## Key prompts of the big map ([NaviMap]) below its panel. The panel is a [Container]: it clips
## and stretches its own children, so the bar lives next to it and follows its rect.

## Gap between the map's lower edge and the bar.
const GAP := 6.0
## Width of the glass rim around the map.
const RIM := 2.0

var map: Control = null
## Glass rim behind the map: the map masks its own children, so it cannot carry one.
var rim := Panel.new()


## A bar with [param keys] / [param pad] hints for [param p_map]; it puts itself below the map.
static func attach(p_map: Control, keys: Array, pad: Array) -> MapHintBar:
	var bar := MapHintBar.new(5, 5)
	bar.name = "KarteHinweise"
	bar.map = p_map
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.visible = false
	bar.set_hints(keys, pad)
	p_map.add_sibling.call_deferred(bar)
	bar._add_rim.call_deferred()
	return bar


func _process(delta: float) -> void:
	super(delta)
	follow()


## Puts the bar under the map and shows it with it; frees itself once the map is gone.
func follow() -> void:
	if not is_instance_valid(map):
		rim.queue_free()
		queue_free()
		return
	if get_parent() == null or map.get_parent() != get_parent():
		visible = false
		rim.visible = false
		return
	visible = map.is_visible_in_tree()
	rim.visible = visible
	if visible:
		place()


## Puts the bar right below the map, as wide as the map.
func place() -> void:
	var at := map.position + Vector2(0.0, map.size.y + GAP)
	rim.position = map.position - Vector2(RIM, RIM)
	rim.size = map.size + Vector2(RIM, RIM) * 2.0
	if position != at:
		position = at
	var want := Vector2(map.size.x, get_combined_minimum_size().y)
	if size != want:
		size = want


func _add_rim() -> void:
	if not is_instance_valid(map) or map.get_parent() == null:
		return
	rim.name = "KarteRahmen"
	rim.visible = false
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonMenuStyle.glass_panel(rim, NeonMenuBg.Kind.PANEL, NeonMenuStyle.RADIUS_WINDOW + RIM)
	map.get_parent().add_child(rim)
	map.get_parent().move_child(rim, map.get_index())
