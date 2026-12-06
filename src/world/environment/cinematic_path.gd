class_name CinematicPath
extends RefCounted
## Closed track of waypoints for the camera ride in the menu background.
##
## Waypoints are in the xz plane as [Vector2] (x = world x, y = world z).
## The track is a closed polyline: the last point connects
## back to the first. [method sample] returns the position after the
## distance traveled, [method direction] the normalized direction of the edge
## and [method look_target] a look point ahead, so the
## camera swings smoothly into the curves.

## Waypoints in the xz plane.
var points: Array[Vector2] = []
## Length of edge i from point i to the next point.
var _lengths: Array[float] = []
## Total length of the closed polyline.
var total: float = 0.0


## Creates points and computes [member _lengths] and [member total].
static func from_points(pts: Array[Vector2]) -> CinematicPath:
	var path := CinematicPath.new()
	path.points = pts
	path._compute()
	return path


## Computes the edge lengths (including the closing edge) and the total length.
func _compute() -> void:
	_lengths.clear()
	total = 0.0
	var n: int = points.size()
	for i: int in n:
		var length: float = points[(i + 1) % n].distance_to(points[i])
		_lengths.append(length)
		total += length


## Position after traveled distance [distance]; any size or
## negative, wrapped over [member total], linearly interpolated on the edge.
func sample(distance: float) -> Vector2:
	if total <= 0.0:
		return Vector2.ZERO
	var d: float = fposmod(distance, total)
	var acc: float = 0.0
	for i: int in _lengths.size():
		var length: float = _lengths[i]
		if d < acc + length:
			var t: float = (d - acc) / length
			return points[i].lerp(points[(i + 1) % points.size()], t)
		acc += length
	return points[0]


## Normalized direction of the edge at this spot; default look toward +z
## if the track has no length or an edge is degenerate.
func direction(distance: float) -> Vector2:
	if total <= 0.0:
		return Vector2(0.0, 1.0)
	var d: float = fposmod(distance, total)
	var acc: float = 0.0
	for i: int in _lengths.size():
		var length: float = _lengths[i]
		if d < acc + length:
			var edge: Vector2 = points[(i + 1) % points.size()] - points[i]
			if edge.length() > 0.0:
				return edge.normalized()
			return Vector2(0.0, 1.0)
		acc += length
	return Vector2(0.0, 1.0)


## Look point [ahead] track meters ahead: swings the camera smoothly into the
## curves, because near a curve it lies on the next edge.
func look_target(distance: float, ahead: float) -> Vector2:
	return sample(distance + ahead)
