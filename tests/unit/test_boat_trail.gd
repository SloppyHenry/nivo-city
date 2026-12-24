extends "res://tests/test_case.gd"
## The churned band behind a boat ([BoatTrail]) reaches up to its stern at any speed and frame
## rate and begins there soft and narrow.

const NEAR := 0.3


## A boat driving [param v] m/s towards +x for 3 s at [param fps]; the trail and the boat.
func _drive(v: float, fps: float, curve := 0.0) -> Array:
	var boat := Node3D.new()
	boat.set_meta(WaveHull.META, BoatPhysics.HULL)
	boat.set_meta(WaveHull.BOW_META, Vector3.BACK)
	var trail := BoatTrail.new()
	var e := WaterOccupants.Entry.new()
	e.body = boat
	var now := 0.0
	var yaw := PI * 0.5
	for i: int in int(3.0 * fps):
		now += 1.0 / fps
		yaw += curve / fps
		var way := Vector3(sin(yaw), 0.0, cos(yaw))
		boat.position += way * v / fps
		boat.rotation.y = yaw
		e.pos = boat.position
		e.velocity = way * v
		trail.step(1.0 / fps, [e], now)
		_check(trail, boat, now, "%d m/s, %d fps" % [v, fps])
	return [trail, boat, e, now]


## The newest end lies at the transom: not in front of it by more than the hull hides, not
## further than [constant NEAR] behind it.
func _check(trail: BoatTrail, boat: Node3D, now: float, name: String) -> void:
	var points := trail.path(boat.get_instance_id())
	if points.size() < 2:
		return
	var band := BoatTrail.band_of(points, now)
	var stern := BoatPhysics.HULL.x * WaveHull.WATERLINE.x * 0.5
	var end := boat.transform.affine_inverse() * Vector3(band[-1].x, boat.position.y, band[-1].y)
	assert_true(-end.z - stern < NEAR and -end.z > stern - NEAR, "%s: at the stern" % name)
	assert_almost_eq(end.x, 0.0, 0.05, "%s: behind the middle" % name)
	assert_eq(band[-1].w, 0.0, "%s: no foam at its very end" % name)


func test_band_reaches_the_stern() -> void:
	for v: float in [5.0, 13.0]:
		for fps: float in [10.0, 60.0]:
			for curve: float in [0.0, 0.7]:
				var run := _drive(v, fps, curve)
				var trail: BoatTrail = run[0]
				var points := trail.path((run[1] as Node3D).get_instance_id())
				# In a curve the stern swings out, faster than the boat drives.
				var stern := Vector2(v, curve * BoatPhysics.HULL.x * BoatTrail.TRANSOM).length()
				var most := maxf(BoatTrail.SPACING + stern / 60.0, stern / fps) + 0.01
				for i: int in points.size() - 1:
					var gap := points[i] - points[i + 1]
					assert_true(Vector2(gap.x, gap.y).length() <= most, "no long gaps")
				var band := BoatTrail.band_of(points, run[3])
				assert_true(band[-1].z < band[0].z * 0.4, "narrow at the stern")
				assert_eq(band[0].w, 1.0, "full further back")
				trail.free()
				run[1].free()


func test_standing_boat_lets_its_band_run_out() -> void:
	var run := _drive(8.0, 30.0)
	var trail: BoatTrail = run[0]
	var id := (run[1] as Node3D).get_instance_id()
	var e: WaterOccupants.Entry = run[2]
	e.velocity = Vector3.ZERO
	trail.step(0.1, [e], float(run[3]) + 0.1)
	assert_false(trail.heads.has(id), "no new churn")
	assert_true(trail.trails.has(id), "the old one stays a while")
	trail.step(0.1, [e], float(run[3]) + BoatTrail.LIFE + 0.1)
	assert_false(trail.trails.has(id), "and is gone after its life")
	trail.free()
	run[1].free()
