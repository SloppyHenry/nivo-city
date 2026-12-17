class_name RoadLabel
extends Label
## Label at the pointer while building roads: length, radius, slope, new junctions,
## things that make way; invalid = red with a reason.

const GAP := Vector2(18.0, 14.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", 8)
	add_theme_constant_override("outline_size", 3)
	add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	visible = false


## Sets text and color and attaches it at [screen] (window pixels).
func show_at(screen: Vector2, text_value: String, valid: bool) -> void:
	text = text_value
	add_theme_color_override("font_color", NeonPalette.UI_TEXT if valid else NeonPalette.SIGNAL_RED)
	position = screen + GAP
	visible = true


## Label text from the measurements.
static func describe(info: Dictionary) -> String:
	var parts: Array[String] = ["%d m" % roundi(info["length"])]
	if info.has("angle_deg") and is_finite(float(info["angle_deg"])):
		parts.append("%d°" % roundi(float(info["angle_deg"])))
	if is_finite(info["radius"]):
		parts.append("Radius %d m" % roundi(info["radius"]))
	if info.has("end_height"):
		parts.append("Höhe %+d m" % roundi(float(info["end_height"])))
	parts.append("Steigung %d %%" % roundi(info["grade"] * 100.0))
	if int(info["crossings"]) > 0:
		parts.append("%d Kreuzung(en)" % info["crossings"])
	if int(info["blocked"]) > 0:
		parts.append("%d weichen" % info["blocked"])
	if info["bridge"]:
		parts.append("Brücke")
	var text := " · ".join(parts)
	if not str(info["reason"]).is_empty():
		text += "\n" + str(info["reason"])
	return text
