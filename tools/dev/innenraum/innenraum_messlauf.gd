class_name InnenraumMesslauf
extends Node
## Measurement run of the interior test scene: approaching, entering and leaving
## without a loading screen, elevator with doors, apartment with fade. Counts the
## frames over 33 ms per section and takes the screenshots for the report.

const HITCH_MS := 33.0
const BUDE := 0
const WOHN := 1
const WACHE := 2
## Path in the lobby from mt_wohn around the reception desk to cabin 1 (model-local).
const LOBBY_PATH: Array[Vector3] = [
	Vector3(1.8, 0, -5.0), Vector3(1.8, 0, -2.1), Vector3(0.5, 0, -2.1)
]

var _t: InnenraumTest = null
var _w: InnenraumWalker = null
var _s: InteriorStreamer = null
var _lines: Array[String] = []


func start(test: InnenraumTest) -> void:
	_t = test
	_w = test.get("walker")
	_s = test.get("streamer")
	_run.call_deferred()


func _run() -> void:
	await _wait(2.0)  # Start and first shaders
	if OS.get_cmdline_user_args().has("--nur-kabine"):  # Stutter when leaving the cabin
		await _approach(WOHN, "lobby", false)
		await _to_lift()
		await _walk_out(WOHN, "kabine_verlassen")
		print("  ", _lines[-1])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("--nur-wohnung"):
		await _instance()
		get_tree().quit()
		return
	await _approach(WACHE, "wache", true)
	await _walk_out(WACHE, "wache_verlassen")
	await _approach(BUDE, "pommesbude", false)
	await _walk_out(BUDE, "pommesbude_verlassen")
	await _approach(WOHN, "mt_wohn_lobby", false)
	await _to_lift()
	await _lift_panel(5)
	await _lift(20)
	await _lift(0)
	await _walk_out(WOHN, "mt_wohn_verlassen")
	await _instance()
	_w.global_position = Vector3(-200, 0.3, -150)
	await _wait(7.0)
	var free := _s.room_of(BUDE) == null and _s.room_of(WOHN) == null and _s.room_of(WACHE) == null
	_section("weggehen_freigabe", "Innenräume frei: %s" % free)
	print("MESSUNG Mischform (Abschnitt | Bilder | max ms | > 33 ms | Hinweis)")
	for l: String in _lines:
		print("  ", l)
	get_tree().quit()


## From 30 m in front of the door inward; photos in front of the door, in the frame and inside.
func _approach(site: int, label: String, photos: bool) -> void:
	var door := _s.door_world(site)
	var out_dir := _s.door_outward(site)
	_w.global_position = door + out_dir * 30.0 + Vector3(0, 0.3, 0)
	await _wait(1.0)
	_t.take_frames()
	var shown := await _go(door + out_dir * 3.0, site) + 3.0
	if photos:
		await _wait(0.3)
		await _t.shot("1_aussen_vor_tuer")
	await _go(door, site)
	if photos:
		await _t.shot("2_im_tuerrahmen")
	await _go(door - out_dir * 1.6, site)
	await _wait(1.0)
	await _t.shot("3_innen_" + label)
	_section(label, "Innen da %.0f m vor der Tür%s" % [shown, _stuck(door - out_dir * 1.6)])


func _walk_out(site: int, label: String) -> void:
	var door := _s.door_world(site)
	var out_dir := _s.door_outward(site)
	_t.take_frames()
	if site == WOHN:
		var room := _s.room_of(WOHN)
		for i: int in range(LOBBY_PATH.size() - 1, -1, -1):
			await _go(room.to_global(LOBBY_PATH[i]), site)
	await _go(door - out_dir * 1.2, site)
	await _go(door + out_dir * 8.0, site)
	await _wait(0.5)
	_section(label, _stuck(door + out_dir * 8.0).trim_prefix(", "))


## Walk to cabin 1 in the lobby and look out of the door.
func _to_lift() -> void:
	var room := _s.room_of(WOHN)
	var lift := room.lifts[0]
	for p: Vector3 in LOBBY_PATH:
		await _go(room.to_global(p), WOHN)
	await _go(room.to_global(lift.position), WOHN)
	if room.lift_at(room.to_local(_w.global_position)) < 0:
		_w.global_position = room.to_global(lift.position) + Vector3(0, 0.1, 0)
		_lines.append("(Kabine nicht erreicht, hingesetzt)")
	# View into the cabin: the camera stands in the hallway and sees doors and figure.
	var f := room.to_global(Vector3.ZERO) - room.to_global(lift.facing)
	_w.rotation.y = atan2(-f.x, -f.z)
	await _wait(0.5)


func _lift(floor_index: int) -> void:
	await _wait(0.5)
	_t.take_frames()
	var t0 := Time.get_ticks_msec()
	var room := _s.room_of(WOHN)
	_t.call_lift(WOHN, floor_index)
	await _wait(0.5)
	if floor_index == 5:
		await _t.shot("4_aufzug_tueren_zu")
	await _s.lift_arrived
	var ms := Time.get_ticks_msec() - t0
	await _wait(0.8)
	await _t.shot("5_aufzug_etage_%d" % floor_index)
	_section("aufzug_e%d" % floor_index, "Fahrt %d ms, Etage %d" % [ms, room.current_floor])


## Like a player at the keypad: open, first choose 3, then 5 after all.
## The doors may only close once and open once.
func _lift_panel(floor_index: int) -> void:
	await _wait(0.5)
	_t.take_frames()
	var room := _s.room_of(WOHN)
	var moves: Array[bool] = []
	var count := func(open: bool) -> void: moves.append(open)
	room.lifts[0].doors_moved.connect(count)
	var panel := _t.use_panel()
	await _wait(0.4)
	panel.move(0, 0)
	for i: int in 3:
		panel.move(1, 0)
		await _wait(0.15)
	await _t.shot("4_tastenfeld")
	panel.press()
	await _wait(0.2)
	panel.selected = floor_index
	panel.press()
	await _wait(0.9)
	await _t.shot("4_tastenfeld_fahrt")
	await _s.lift_arrived
	room.lifts[0].doors_moved.disconnect(count)
	await _wait(0.8)
	await _t.shot("5_aufzug_etage_%d" % floor_index)
	var note := "Etage %d, Türbewegungen %s" % [room.current_floor, moves]
	_section("aufzug_e%d_tastenfeld" % floor_index, note)


## Apartment as a special place: fade out, load, furniture, go there, fade in.
func _instance() -> void:
	var fade: ColorRect = _t.fade
	_t.request_furniture()
	_t.take_frames()
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.3)
	var site := _s.open_instance("innen/wohnen/einzimmer")
	await tw.finished
	var t_end := Time.get_ticks_msec() + 15000
	while _s.room_of(site) == null and Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
	var room := _s.room_of(site)
	_t.furnish(room)
	# A bit further into the room so the camera doesn't stand in the door.
	_w.global_position = room.to_global(room.arrival() - room.door_outward() * 1.6)
	_w.rotation.y = PI
	await get_tree().process_frame
	var back := create_tween()
	back.tween_property(fade, "modulate:a", 0.0, 0.3)
	await back.finished
	await _wait(1.0)
	await _t.shot("6_wohnung")
	_section("wohnung_blende")
	_s.close(site)


## Walks to [goal]; returns how far before the goal the interior of [site] appeared.
func _go(goal: Vector3, site: int) -> float:
	_w.goal = goal
	var shown := -1.0 if _s.room_of(site) == null else 99.0
	var t_end := Time.get_ticks_msec() + 20000
	while not _w.at_goal() and Time.get_ticks_msec() < t_end:
		if shown < 0.0 and _s.room_of(site) != null:
			shown = Vector2(_w.global_position.x - goal.x, _w.global_position.z - goal.z).length()
		await get_tree().process_frame
	_w.goal = Vector3.INF
	return shown


func _stuck(goal: Vector3) -> String:
	var d := Vector2(_w.global_position.x - goal.x, _w.global_position.z - goal.z).length()
	return "" if d < 0.5 else ", HÄNGT bei %s" % _w.global_position.snapped(Vector3.ONE * 0.1)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _section(label: String, note := "") -> void:
	var frames: PackedFloat32Array = _t.take_frames()
	var worst := 0.0
	var hitches := 0
	for f: float in frames:
		worst = maxf(worst, f)
		if f > HITCH_MS:
			hitches += 1
	_lines.append("%s | %d | %.1f | %d | %s" % [label, frames.size(), worst, hitches, note])
