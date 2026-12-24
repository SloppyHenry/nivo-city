class_name RoadLabel
extends Label
## Label at the pointer while building roads: length, radius, slope, new junctions,
## things that make way; invalid = red with a reason.

const GAP := Vector2(18.0, 14.0)
## Distance to the edge of the window; without room on the right it stands left.
const EDGE := 6.0
## What the pointer snapped to ([RoadSnap.snap] kind), shown first.
const SNAP_NAMES := {
	"node": "an Knoten",
	"street": "an Straße",
	"guide": "an Hilfslinie",
	"angle": "Winkelraster",
	"length": "Längenraster",
}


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
	reset_size()
	var right := get_viewport_rect().size.x - size.x - EDGE
	position = screen + GAP
	if position.x > right:
		position.x = maxf(EDGE, minf(right, screen.x - GAP.x - size.x))
	visible = true


## Label text from the measurements.
static func describe(info: Dictionary) -> String:
	var parts: Array[String] = []
	if SNAP_NAMES.has(info.get("snap", "")):
		parts.append(SNAP_NAMES[info["snap"]])
	parts.append("%d m" % roundi(info["length"]))
	if info.has("angle_deg") and is_finite(float(info["angle_deg"])):
		parts.append("%d°" % roundi(float(info["angle_deg"])))
	if is_finite(info["radius"]):
		parts.append("Radius %d m" % roundi(info["radius"]))
	if info.has("start_height") and absf(float(info["start_height"])) >= 0.5:
		parts.append("Start %+d m" % roundi(float(info["start_height"])))
	if info.has("end_height"):
		parts.append("Höhe %+d m" % roundi(float(info["end_height"])))
	for kind: int in [StreetKind.BRIDGE, StreetKind.TUNNEL]:
		var l := float(info.get("len_%d" % kind, 0.0))
		if l >= 1.0:
			parts.append("%s %d m" % [StreetKind.NAMES[kind], roundi(l)])
	if int(info.get("over", 0)) > 0:
		parts.append("%d kreuzungsfrei" % int(info["over"]))
	parts.append("Steigung %d %%" % roundi(info["grade"] * 100.0))
	var junctions := int(info["crossings"]) - int(info.get("over", 0))
	if junctions > 0:
		parts.append("%d Kreuzung(en)" % junctions)
	if int(info["blocked"]) > 0:
		parts.append("%d weichen" % info["blocked"])
	if info["bridge"] and float(info.get("len_%d" % StreetKind.BRIDGE, 0.0)) < 1.0:
		parts.append("Brücke")
	var text := " · ".join(parts)
	if not str(info["reason"]).is_empty():
		text += "\n" + str(info["reason"])
	return text
