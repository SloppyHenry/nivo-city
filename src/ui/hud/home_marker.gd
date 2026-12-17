class_name HomeMarker
extends RefCounted
## The own apartment on the minimap and the navi map: a small house that always shows,
## pulled to the edge when the building is out of view. Display only; where the home is
## comes from the `leben` section ([ServerHomes.home_id], Rust `wohnen.rs`).

const COLOR := NeonPalette.NEON_GREEN
const LABEL := "Zuhause"


## World xz of the primary apartment in [param life]; [constant Vector2.INF] without one.
static func of(life: Dictionary) -> Vector2:
	for i: Variant in life.get("immobilien", []):
		if i is Dictionary and str((i as Dictionary).get("typ", "")) == "wohnung":
			var d := i as Dictionary
			if d.has("x") and d.has("z"):
				return Vector2(float(d["x"]), float(d["z"]))
	return Vector2.INF


## A house of [param half] pixels half width with its base centred on [param at].
static func draw(canvas: CanvasItem, at: Vector2, half: float = 4.0) -> void:
	var roof := PackedVector2Array(
		[
			at + Vector2(-half - 1.0, -half),
			at + Vector2(0, -half * 2.2),
			at + Vector2(half + 1.0, -half)
		]
	)
	var body := Rect2(at + Vector2(-half, -half), Vector2(half * 2.0, half * 1.6))
	canvas.draw_rect(body.grow(1.0), NeonPalette.SIGN_PANEL)
	canvas.draw_colored_polygon(roof, COLOR)
	canvas.draw_rect(body, COLOR)
	var door := Rect2(at + Vector2(-half * 0.3, -half * 0.1), Vector2(half * 0.6, half * 0.7))
	canvas.draw_rect(door, NeonPalette.SIGN_PANEL)
