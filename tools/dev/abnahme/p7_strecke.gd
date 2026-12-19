class_name P7Strecke
extends RefCounted
## Test track of the street engine on free ground: straight, 90° curves with 20/40/80 m
## radius per street class, T junctions at 30/45/60/90° (same and different classes),
## a curve straight into a junction, a five-arm junction and a boulevard S curve.
## Everything a second time on a slope. Curves are drawn like the editor draws them
## ([RoadCurve]: Bézier from start, corner and end).

## Spacing of the test pieces in m.
const PITCH := 300.0
## Pieces per row.
const ROW := 6
## Slope of the hillside copy (rise per m along x + z).
const SLOPE := 0.06
## Offset of the hillside copy in z.
const HILL_Z := 2100.0
const CURVE_CLASSES: Array[int] = [0, 1, 2, 3, 5, 9, 10]
const RADII: Array[float] = [20.0, 40.0, 80.0]
const ANGLES: Array[float] = [30.0, 45.0, 60.0, 90.0]

var plan := StreetPlanData.new()
## Name -> center (Vector3) of every piece, for cameras and reports.
var spots := {}
## Name -> xz bounds (Rect2) of the center lines of every piece.
var rects := {}
var _slot := 0
var _name := ""
var _hill := false


## Builds the whole track (flat and slope).
static func build() -> P7Strecke:
	var t := P7Strecke.new()
	t.plan.half_extent = 3000.0
	for hill: bool in [false, true]:
		t._hill = hill
		t._slot = 0
		t._pieces()
	return t


func _pieces() -> void:
	_straight()
	for cls: int in CURVE_CLASSES:
		for r: float in RADII:
			_curve(cls, r)
	for a: float in ANGLES:
		_tee(a, 3, 3)
		_tee(a, 1, 2)
	_curve_into_junction()
	_five_arms()
	_s_curve()


## Origin of the next piece.
func _next(name: String) -> Vector2:
	var o := Vector2(float(_slot % ROW) * PITCH, float(_slot / ROW) * PITCH)
	if _hill:
		o.y += HILL_Z
	_slot += 1
	_name = ("hang_" if _hill else "") + name
	spots[_name] = _v3(o)
	return o


func _v3(p: Vector2) -> Vector3:
	var y := (p.x + p.y) * SLOPE if _hill else 0.0
	return Vector3(p.x, y, p.y)


func _road(cls: int, pts: PackedVector2Array) -> void:
	var r := StreetPlanData.Poly.new()
	r.cls = cls
	r.name = "P7 %d" % plan.roads.size()
	var box: Rect2 = rects.get(_name, Rect2(pts[0], Vector2.ZERO))
	for p: Vector2 in pts:
		r.points.append(_v3(p))
		box = box.expand(p)
	rects[_name] = box
	plan.roads.append(r)


func _straight() -> void:
	var o := _next("gerade")
	_road(3, PackedVector2Array([o + Vector2(-60, 0), o + Vector2(60, 0)]))


## Lead-in, 90° editor curve of radius [r], lead-out.
func _curve(cls: int, r: float) -> void:
	var o := _next("kurve_%d_r%d" % [cls, int(r)])
	var a := o + Vector2(-r - 30.0, -r * 0.5)
	var p0 := o + Vector2(-r, -r * 0.5)
	var c := o + Vector2(0.0, -r * 0.5)
	var p1 := o + Vector2(0.0, r * 0.5)
	var pts := PackedVector2Array([a])
	pts.append_array(RoadCurve.bezier(p0, c, p1))
	pts.append(p1 + Vector2(0, 30))
	_road(cls, pts)


## Through road of class [main] and a branch of class [side] at [deg] degrees.
func _tee(deg: float, main: int, side: int) -> void:
	var o := _next("einmuendung_%d_%d_%d" % [int(deg), main, side])
	_road(main, PackedVector2Array([o + Vector2(-70, 0), o + Vector2(70, 0)]))
	var d := Vector2.from_angle(deg_to_rad(-deg))
	_road(side, PackedVector2Array([o, o + d * 70.0]))


## Branch that leaves a junction in a tight curve (R ~ 30 m).
func _curve_into_junction() -> void:
	var o := _next("kurve_in_kreuzung")
	_road(3, PackedVector2Array([o + Vector2(-70, 0), o + Vector2(70, 0)]))
	var pts := RoadCurve.bezier(o, o + Vector2(0, -30), o + Vector2(30, -30))
	pts.append(o + Vector2(80, -30))
	_road(3, pts)


func _five_arms() -> void:
	var o := _next("fuenf_arme")
	for deg: float in [0.0, 60.0, 140.0, 200.0, 290.0]:
		var d := Vector2.from_angle(deg_to_rad(deg))
		_road(3, PackedVector2Array([o, o + d * 70.0]))


## Boulevard S curve: two opposite editor arcs of about 80 m.
func _s_curve() -> void:
	var o := _next("s_kurve")
	var pts := PackedVector2Array([o + Vector2(-180, -80)])
	pts.append_array(RoadCurve.bezier(o + Vector2(-80, -80), o + Vector2(0, -80), o))
	var tail := RoadCurve.bezier(o, o + Vector2(0, 80), o + Vector2(80, 80))
	tail.remove_at(0)
	pts.append_array(tail)
	pts.append(o + Vector2(180, 80))
	_road(1, pts)
