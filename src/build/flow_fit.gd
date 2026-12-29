class_name FlowFit
extends RefCounted
## Widths of flow containers in the bars of the map editor.


## A flow is as wide as its row, at most [param w]; flows inside it first.
static func fit(c: Control, w: float) -> void:
	for n: Node in c.get_children():
		if n is FlowContainer:
			fit(n as Control, w)
	c.custom_minimum_size.x = minf(row_width(c), w)


## Width of all visible children of [param c] side by side.
static func row_width(c: Control) -> float:
	var w := 0.0
	var sep := float(c.get_theme_constant("h_separation"))
	for n: Node in c.get_children():
		var k := n as Control
		if k != null and k.visible:
			w += k.get_combined_minimum_size().x + sep
	return w
