extends "res://tests/test_case.gd"
## FrontYardPlanner (P4): Pflanzen nur vor zurückgesetzten Gebäuden, mittig im
## Streifen zwischen Fassade und Blockkante.


func _host(setback: float) -> GlbPlacement:
	var p := GlbPlacement.new()
	# Gebäude 10 x 8 m, Front zeigt nach -z (Straße bei z = -setback)
	p.transform = GlbPlacement.frame(Vector2.ZERO, Vector2.RIGHT, Vector2(0, -1), 0.0)
	p.footprint = PackedVector2Array([Vector2(-5, 0), Vector2(5, 0), Vector2(5, 8), Vector2(-5, 8)])
	p.setback = setback
	return p


func test_no_yard_without_setback() -> void:
	var rects := {"buesche/kugelbusch": Rect2(-0.5, -0.5, 1, 1)}
	var out := FrontYardPlanner.plan([_host(0.5)] as Array[GlbPlacement], rects, 1)
	assert_eq(out.size(), 0, "kein Vorgarten bei 0,5 m")


func test_yard_in_front_strip() -> void:
	var rects := {"buesche/kugelbusch": Rect2(-0.5, -0.5, 1, 1)}
	var out := FrontYardPlanner.plan([_host(3.0)] as Array[GlbPlacement], rects, 1)
	assert_eq(out.size(), 2, "10 m Fassade -> 2 Pflanzen")
	for p: GlbPlacement in out:
		var c := Vector2.ZERO
		for v: Vector2 in p.footprint:
			c += v / p.footprint.size()
		assert_almost_eq(c.y, -1.5, 0.05, "mittig im 3-m-Streifen vor der Fassade")
