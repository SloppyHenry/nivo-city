extends SceneTree
## Provokes a crash in the audio thread: changes the buses while it mixes, without the audio lock
## or ("lock") with it. Linux survives all of them (2026-12), macOS is still to be tried.
##   godot --headless --path . --script tools/dev/messung/bus_race.gd -- <rename|add|effect> [lock]

const SECONDS := 40


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var safe := "lock" in args
	var base := AudioServer.bus_count
	for i: int in 24:
		AudioServer.add_bus()
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Ziel")
	var end := Time.get_ticks_msec() + SECONDS * 1000
	var rounds := 0
	var mixes := 0
	var since := 0.0
	while Time.get_ticks_msec() < end:
		if safe:
			AudioServer.lock()
		match args[0]:
			"rename":
				AudioServer.set_bus_name(base, "Ziel" if rounds % 2 == 0 else "Anders")
			"add":
				if AudioServer.bus_count < base + 200:
					AudioServer.add_bus()
					AudioServer.set_bus_name(AudioServer.bus_count - 1, "Neu%d" % rounds)
				else:
					while AudioServer.bus_count > base + 24:
						AudioServer.remove_bus(AudioServer.bus_count - 1)
			"effect":
				if AudioServer.get_bus_effect_count(base) < 4:
					AudioServer.add_bus_effect(base, AudioEffectReverb.new())
				else:
					AudioServer.remove_bus_effect(base, 0)
		if safe:
			AudioServer.unlock()
		rounds += 1
		var now := AudioServer.get_time_since_last_mix()
		mixes += int(now < since)
		since = now
		if rounds % 200000 == 0:
			await process_frame
	print("RACE survived %s, %d rounds, %d mixes, lock %s" % [args[0], rounds, mixes, safe])
	quit()
