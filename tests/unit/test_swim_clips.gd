extends "res://tests/test_case.gd"
## Swimming and diving clips: on every body of the player figures ([SwimClips]) and which one a
## figure shows when ([SwimMotion], [RemoteSwim]).

const DT := 1.0 / 60.0
const DIR := "res://assets/models/nivopixelv2/koerper/"
const P := AvatarSwim.Posture


func _run(m: SwimMotion, posture: int, speed: float, secs: float, climbing := false) -> void:
	for i: int in ceili(secs / DT):
		m.update(null, posture, speed, 1.0, climbing, DT)


func test_every_body_gets_all_clips_on_its_own_bones() -> void:
	var bodies := 0
	for f: String in ResourceLoader.list_directory(DIR):
		if not f.ends_with(".glb"):
			continue
		bodies += 1
		var rig := V2Rig.new()
		rig._swap_body(DIR + f)
		var root := rig.player.get_node(rig.player.root_node)
		for n: StringName in SwimClips.LOOPS + SwimClips.ONCE:
			assert_true(rig.player.has_animation(n), "%s: %s" % [f, n])
			var a := rig.player.get_animation(n)
			var looping := a.loop_mode == Animation.LOOP_LINEAR
			assert_eq(looping, SwimClips.LOOPS.has(n), "%s: %s Schleife" % [f, n])
			assert_true(a.get_track_count() > 20, "%s: %s Spuren" % [f, n])
			for i: int in a.get_track_count():
				var path := a.track_get_path(i)
				var sk := root.get_node_or_null(NodePath(path.get_concatenated_names()))
				var bone := path.get_concatenated_subnames()
				var known := sk is Skeleton3D and (sk as Skeleton3D).find_bone(bone) >= 0
				if not known:
					assert_true(false, "%s: %s Spur %s" % [f, n, path])
		rig.free()
	assert_true(bodies >= 23, "Körper geprüft: %d" % bodies)


func test_once_clips_last_as_long_as_the_motion_waits() -> void:
	var rig := V2Rig.new()
	rig._swap_body(DIR + "koerper_base.glb")
	for n: StringName in SwimMotion.LENGTHS:
		var secs := rig.player.get_animation(n).length
		assert_almost_eq(secs, float(SwimMotion.LENGTHS[n]), 0.02, "Länge %s" % n)
	rig.free()


func test_surface_dive_and_back() -> void:
	var m := SwimMotion.new()
	_run(m, P.SWIM, 1.2, 0.5)
	assert_eq(m.clip, SwimClips.BREAST, "schwimmt")
	_run(m, P.SWIM, 0.0, 0.5)
	assert_eq(m.clip, SwimClips.TREAD, "tritt Wasser")
	_run(m, P.DIVE, 1.0, 0.5)
	assert_eq(m.clip, SwimClips.DOWN, "taucht ab")
	_run(m, P.DIVE, 1.0, 1.0)
	assert_eq(m.clip, SwimClips.DIVE, "taucht")
	_run(m, P.SWIM, 1.2, 0.5)
	assert_eq(m.clip, SwimClips.UP, "taucht auf")
	_run(m, P.SWIM, 1.2, 1.0)
	assert_eq(m.clip, SwimClips.BREAST, "schwimmt weiter")
	_run(m, P.DIVE, 1.0, 1.5)
	_run(m, P.SWIM, 0.0, 0.1)
	assert_eq(m.clip, SwimClips.TREAD, "taucht im Stand auf: nicht aus dem Wasser gehoben")


func test_strokes_follow_the_speed_softly() -> void:
	var m := SwimMotion.new()
	_run(m, P.SWIM, 1.2, 0.5)
	assert_eq(m.clip, SwimClips.BREAST, "normal: Brust")
	_run(m, P.SWIM, 2.0, 0.3)
	assert_eq(m.clip, SwimClips.CRAWL, "Übergang: ruhiges Kraulen")
	_run(m, P.SWIM, 2.0, 0.6)
	assert_eq(m.clip, SwimClips.SPRINT, "schnell: sportlich")
	_run(m, P.SWIM, 1.7, 0.5)
	assert_eq(m.clip, SwimClips.SPRINT, "knapp darunter kein Wechsel")
	_run(m, P.SWIM, 1.2, 0.35)
	assert_eq(m.clip, SwimClips.CRAWL, "zurück über ruhiges Kraulen")
	_run(m, P.SWIM, 1.2, 0.5)
	assert_eq(m.clip, SwimClips.BREAST, "wieder Brust")


func test_fins_kick_and_hands_hit_the_water_in_time() -> void:
	var a := Avatar.new()
	var cfg := AvatarProfile.config(AvatarProfile.fallback("gast"))
	a.apply(cfg)
	var m := SwimMotion.new()
	var hits := 0
	for i: int in 120:
		m.update(a.motion, P.SWIM, 1.15, 2.0, false, DT)
		a.player.advance(DT)
		hits += m.strokes.size()
	assert_true(hits >= 2 and hits <= 5, "2 s Brust: %d Schläge" % hits)
	cfg.accessories.append(DiveGear.FINS)
	a.apply(cfg)
	m.update(a.motion, P.SWIM, 1.15, 2.0, false, DT)
	assert_eq(m.clip, SwimClips.FINS, "mit Flossen")
	a.free()


func test_body_floats_on_the_waves_and_comes_to_rest() -> void:
	var body := Node3D.new()
	var bob := SwimBob.new()
	var low := INF
	var high := -INF
	for i: int in 300:
		WaterChop.clock += DT
		bob.show_on(body, Vector3(500, 0, 500), 0.4, WorldGround.Y_WATER, true, DT)
		low = minf(low, body.position.y)
		high = maxf(high, body.position.y)
	assert_true(high - low > 0.02 and high - low < 0.3, "hebt und senkt: %.3f" % (high - low))
	for i: int in 60:
		bob.show_on(body, Vector3(500, 0, 500), 0.4, NAN, false, DT)
	assert_eq(body.position.y, 0.0, "an Land ruhig")
	assert_almost_eq(body.rotation.x, 0.0, 1e-6, "an Land gerade")
	for i: int in 60:
		bob.show_on(body, Vector3(500, 0, 500), 0.4, 3.0, false, DT)
	assert_almost_eq(body.position.y, -TerrainMesh.SINK, 1e-4, "im Wasser der Karte tiefer")
	body.free()


func test_wading_only_in_deeper_water() -> void:
	var m := SwimMotion.new()
	m.update(null, P.WADE, 1.0, 0.2, false, DT)
	assert_eq(m.clip, &"", "flach: gehen")
	m.update(null, P.WADE, 1.0, 0.8, false, DT)
	assert_eq(m.clip, SwimClips.WADE, "hüfttief: waten")
	m.update(null, P.WADE, 0.0, 0.8, false, DT)
	assert_eq(m.clip, &"", "steht")


func test_climbing_plays_once_and_ends_on_land() -> void:
	var m := SwimMotion.new()
	_run(m, P.SWIM, 1.0, 0.2)
	_run(m, P.SWIM, 0.0, 0.5, true)
	assert_eq(m.clip, SwimClips.CLIMB, "zieht sich hoch")
	_run(m, P.DRY, 0.0, 0.2)
	assert_eq(m.clip, SwimClips.CLIMB, "bis zum Ende")
	_run(m, P.DRY, 0.0, 0.5)
	assert_eq(m.clip, &"", "steht an Land")


func test_motion_keeps_the_water_clip_and_returns_to_walking() -> void:
	var a := Avatar.new()
	a.apply(AvatarProfile.config(AvatarProfile.fallback("gast")))
	a.motion.swim(SwimClips.CRAWL, 1.5)
	assert_eq(String(a.player.assigned_animation), String(SwimClips.CRAWL))
	assert_almost_eq(a.player.speed_scale, 1.5, 0.001)
	a.motion.move(1.2)
	assert_eq(
		String(a.player.assigned_animation), String(SwimClips.CRAWL), "Gehen verdrängt es nicht"
	)
	a.motion.swim(&"", 1.0)
	a.motion.move(1.2)
	assert_eq(String(a.player.assigned_animation), AvatarMotion.WALK, "an Land wieder gehen")
	a.free()


func test_other_players_climb_when_the_reported_feet_rise() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)
	var at := Vector3(0, 0, 0)
	var y := WaterQuery.at(at).level - AvatarSwim.FLOAT
	var r := RemoteSwim.new()
	r.report(P.SWIM, y + 0.6)
	r.report(P.SWIM, y)
	r.height(at, DT, null)
	assert_false(r._climbs(), "ins Wasser gesunken: klettert nicht")
	r.report(P.SWIM, y + 0.5)
	r.height(at, DT, null)
	assert_true(r._climbs(), "steigt über die Schwimmhöhe")
	WaterQuery.reset()


func test_camera_stays_out_of_bed_and_bank() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)
	var pivot := Vector3(0, -0.8, 8)
	var free := AvatarWaterFrame.clip_to_water(pivot, pivot + Vector3(0, 0, -4), INF)
	assert_almost_eq(free.z, 4.0, 0.01, "zur Flussmitte frei")
	var clipped := AvatarWaterFrame.clip_to_water(pivot, pivot + Vector3(0, 0, 20), INF)
	var bed := WaterQuery.at(clipped).bed
	assert_true(clipped.z > 8.0 and clipped.z < 20.0, "vor dem Ufer: %.1f" % clipped.z)
	assert_true(clipped.y > bed, "über dem Grund: %.2f" % bed)
	# Looking down from above the bank, but pressed under the surface by the dive.
	var high := AvatarWaterFrame.clip_to_water(pivot, pivot + Vector3(0, 6, 20), -0.5)
	assert_true(high.z < 20.0, "unter Wasser gedrückt: %.1f" % high.z)
	WaterQuery.reset()


## In the game the interiors always set a clip of their own; it must not switch this one off.
func test_camera_clip_holds_with_the_rooms_clip_set() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 40, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)
	var a := AvatarController.new()
	a.camera = OrbitCamera.new()
	a.camera.ceiling_y = -0.5
	a.camera_clip = func(_pivot: Vector3, at: Vector3) -> Vector3: return at
	var pivot := Vector3(0, -0.8, 8)
	var far := pivot + Vector3(0, 6, 20)
	var dry: Vector3 = AvatarWaterFrame.camera_clip(a).call(pivot, far)
	assert_eq(dry, far, "an Land nur die Räume")
	a.swim.posture = P.DIVE
	var wet: Vector3 = AvatarWaterFrame.camera_clip(a).call(pivot, far)
	assert_true(wet.z < 20.0, "im Wasser vor dem Ufer: %.1f" % wet.z)
	a.camera_clip = func(p: Vector3, _at: Vector3) -> Vector3: return p
	var room: Vector3 = AvatarWaterFrame.camera_clip(a).call(pivot, far)
	assert_eq(room, pivot, "die Räume gelten weiter")
	a.camera.free()
	a.free()
	WaterQuery.reset()
