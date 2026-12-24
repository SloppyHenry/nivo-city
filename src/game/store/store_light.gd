class_name StoreLight
extends RefCounted
## Light in a shop: warm lamps under the ceiling, so goods and price tags are easy to see. The
## coloured neon lights the house brings for its look from the street become warm too.

const HEIGHT := 2.55
## One lamp for about so many metres of shop, at most [constant MOST].
const EVERY := 6.5
const MOST := 6
const ENERGY := 1.9
const RANGE := 9.0
const CALM := 0.35


static func hang(plan: Dictionary, view: Node3D) -> void:
	var r: Array = plan["raum"]
	var size := Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
	var across := clampi(ceili(size.x / EVERY), 1, 3)
	var deep := clampi(ceili(size.y / EVERY), 1, floori(float(MOST) / across))
	for i: int in across * deep:
		@warning_ignore("integer_division")
		var cell := Vector2(i % across + 0.5, i / across + 0.5) / Vector2(across, deep)
		var lamp := OmniLight3D.new()
		lamp.name = "Deckenlicht%d" % i
		lamp.light_color = NeonPalette.WINDOW_CREAM
		lamp.light_energy = ENERGY
		lamp.omni_range = RANGE
		lamp.position = Vector3(
			float(r[0]) + cell.x * size.x,
			float(plan["boden"]) + HEIGHT,
			float(r[1]) + cell.y * size.y
		)
		view.add_child(lamp)


## Lights of [param room] over the sales area of [param plan] turn warm and weak.
static func calm(room: Node3D, plan: Dictionary) -> void:
	var r: Array = plan["raum"]
	var area := Rect2(float(r[0]), float(r[1]), 0, 0)
	area.end = Vector2(float(r[2]), float(r[3]))
	for n: Node in room.find_children("*", "OmniLight3D", true, false):
		var lamp := n as OmniLight3D
		var at := room.to_local(lamp.global_position)
		if area.has_point(Vector2(at.x, at.z)):
			lamp.light_color = NeonPalette.LAMP_WARM
			lamp.light_energy = minf(lamp.light_energy, CALM)
