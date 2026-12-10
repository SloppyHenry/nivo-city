class_name HudBody
extends Control
## Base of a HUD style: covers the screen, lets the mouse through and draws a [HudInfo]
## dictionary. [HudView] swaps the body when the style setting changes.

const MARGIN := 8.0
## Room at the top right for the FPS display.
const TOP_RIGHT := 18.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Shows [param info] (see [method HudInfo.of]).
func show_info(_info: Dictionary) -> void:
	pass
