class_name WorldLoader
extends Node
## Runs the loading screen until the playable frame: waits until the world is complete
## (furniture, signs, lane network, cars, citizens, street tiles, terrain), warms up the
## shaders and only releases after [constant STABLE_FRAMES] calm frames.

## Frame time (ms) below which a frame counts as calm (catches real stutters even at 30+ FPS).
const STABLE_MS := 36.0
const STABLE_FRAMES := 30
## Minimum settle time (ms) behind the loading screen so delayed GPU/LOD work finishes.
const MIN_SETTLE_MS := 1200
## Released anyway after this many ms at the latest.
const SETTLE_LIMIT_MS := 12000
## Once nothing is being built any more, waiting longer than this does not make a slow machine
## faster; a single slow frame only costs [constant SETBACK] calm ones.
const CALM_LIMIT_MS := 3000
const SETBACK := 5
const BUILD_LIMIT_MS := 60000
## The first start after an update builds all models anew; giving up early would drop the
## player into an unfinished world.
const SCENE_LIMIT_MS := 240000
## A longer frame counts only this much (ms) towards [constant SCENE_LIMIT_MS]: planning a large
## city is one frame of minutes, and the world is there in the next one.
const LONG_FRAME_MS := 1000
## Work time per frame behind the loading screen (ms).
const BUDGET_MS := 50

var screen: WorldLoadScreen


## Build → play behind the loading screen; immediately without a window.
static func play(build: BuildMode) -> void:
	if (
		DisplayServer.get_name() == "headless"
		or build.mode == BuildSwitch.Mode.SPIELEN
		or WorldLoadScreen.is_active()
	):
		_probe_clock(build)
		build.enter_play()
		return
	_probe_clock(build)
	var on_screen := WorldLoadScreen.open(build.get_tree().root)
	var loader := WorldLoader.new()
	loader.screen = on_screen
	on_screen.add_child(loader)
	loader._switch_to_play(build)


## Attaches a run to [param on_screen]; ends with [method WorldLoadScreen.finish].
static func run(on_screen: WorldLoadScreen) -> void:
	var loader := WorldLoader.new()
	loader.screen = on_screen
	on_screen.add_child(loader)
	loader._run()


func _run() -> void:
	var build := await _wait_for_build()
	if build != null:
		await _finish_world(build)
		screen.world_ready = true
		await _enter_game(build)
		await _near_city(build)
		await _warm_up(build)
		await _settle()
	screen.finish()


func _switch_to_play(build: BuildMode) -> void:
	screen.report("Spurnetz und Verkehr", 0.2)
	await get_tree().process_frame
	build.enter_play()
	await _finish_world(build)
	await _near_city(build)
	await _warm_up(build)
	await _settle()
	screen.finish()


## Waits for the new scene and the end of the build mode setup.
func _wait_for_build() -> BuildMode:
	var last := Time.get_ticks_msec()
	var waited := 0
	while waited < SCENE_LIMIT_MS:
		var scene := get_tree().current_scene
		var build := (null if scene == null else scene.get_node_or_null("BuildMode")) as BuildMode
		if build != null and build.game != null:
			return build
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		waited += waiting(now - last)
		last = now
	push_error("WorldLoader: Welt wurde nicht fertig")
	return null


## What a frame of [param frame_ms] counts as waiting (ms).
static func waiting(frame_ms: int) -> int:
	return mini(frame_ms, LONG_FRAME_MS)


## Works off everything that would otherwise follow after the first frame. The 3D image rests
## meanwhile (saves half the time); per frame many steps run up to [constant BUDGET_MS].
func _finish_world(build: BuildMode) -> void:
	var life := _life(build)
	var view := life.get_viewport() as SubViewport
	var mode := view.render_target_update_mode
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var total := maxi(life.pending_units(), 1)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < BUILD_LIMIT_MS:
		if _work(build, life):
			break
		var left := life.pending_units()
		if left > 0:
			var part := 1.0 - float(left) / maxi(total, left)
			screen.set_step(life.step_name(), lerpf(0.65, 0.84, part))
		else:
			screen.set_step("Straßen ans Gelände anpassen", 0.85)
		await get_tree().process_frame
	view.render_target_update_mode = mode
	build.roads.editor.save_cache_if_wanted()
	# Cars and citizens created late rest while building like all others.
	BuildPlayer.set_processing(build.mode == BuildSwitch.Mode.SPIELEN, life, [])


## Works for one frame; true if nothing is left.
static func _work(build: BuildMode, life: CityLife) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < BUDGET_MS:
		# Terrain first: its street network replaces traffic lights and traffic, once instead of twice.
		if not _settle_build(build):
			OS.delay_msec(1)
			continue
		build.roads.rebuild_life()
		if life.pending_units() > 0:
			life.finish_step()
		else:
			return true
	return false


## New game / load game: the session switches to playing once everything is ready.
func _enter_game(build: BuildMode) -> void:
	if not GameContext.play_only:
		return
	if GameContext.pending_save.is_empty() and build.game.host != null and build.game.net == null:
		WeatherDesk.start_clock(build.game.host, build.map.environment)  # new single-player game
	screen.set_step("Spielstart", 0.86)
	var t0 := Time.get_ticks_msec()
	while build.game.is_booting() and Time.get_ticks_msec() - t0 < SETTLE_LIMIT_MS:
		await get_tree().process_frame
	# Switching to play can redistribute traffic.
	await _finish_world(build)


## Full models around the player ([NearStages]); the rest follows while moving.
func _near_city(build: BuildMode) -> void:
	var stages := build.houses.cells.city().stages
	if stages == null:
		return
	for _i: int in 3:  # the camera reaches the player's place first
		await get_tree().process_frame
	while stages.pending() > 0:
		screen.set_step("Häuser in der Nähe", 0.87)
		stages.work(BUDGET_MS * 1000)
		await get_tree().process_frame


func _warm_up(build: BuildMode) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var warm := ShaderWarmup.new()
	add_child(warm)
	var scene := _life(build).get_parent() as Node3D
	warm.start(scene, _focus_point(build))
	while warm.is_processing():
		screen.set_step("Shader werden vorbereitet", lerpf(0.87, 0.96, warm.progress))
		await get_tree().process_frame


## Releases only once background snow-cap builds and frames have settled smoothly.
func _settle() -> void:
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var calm := 0
	var built := t0
	while Time.get_ticks_msec() - t0 < SETTLE_LIMIT_MS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		last = now
		var elapsed := Time.get_ticks_msec() - t0
		if SnowCaps.is_busy():
			calm = 0
			built = Time.get_ticks_msec()
			screen.set_step("Details werden fertiggestellt", 0.96)
			continue
		calm = calm + 1 if ms < STABLE_MS else maxi(calm - SETBACK, 0)
		var ratio := minf(float(calm) / STABLE_FRAMES, float(elapsed) / MIN_SETTLE_MS)
		screen.set_step("Bildrate wird geprüft", lerpf(0.96, 0.99, clampf(ratio, 0.0, 1.0)))
		if calm >= STABLE_FRAMES and elapsed >= MIN_SETTLE_MS:
			break
		if Time.get_ticks_msec() - built > CALM_LIMIT_MS:
			break


static func _life(build: BuildMode) -> CityLife:
	return build.get_parent().get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife


## Drives the build mode background tasks; true once everything is ready.
static func _settle_build(build: BuildMode) -> bool:
	build.roads.process()
	build.terrain.process()
	return build.roads.is_settled() and not build.terrain.is_busy()


## Center of the warm-up circles: player car or avatar on foot, otherwise the camera target.
static func _focus_point(build: BuildMode) -> Vector3:
	var parent := build.get_parent()
	var drive := parent.get_node_or_null("DriveController") as DriveController
	if build.mode == BuildSwitch.Mode.SPIELEN and drive != null and drive.car != null:
		return drive.car.global_position
	var modes := parent.get_node_or_null("PlayerModeSwitch") as PlayerModeSwitch
	if build.mode == BuildSwitch.Mode.SPIELEN and modes != null and modes.avatar != null:
		return modes.avatar.global_position
	var at := build.cam.target
	return Vector3(at.x, 0.0, at.y)


## A test run from the editor starts with the map's time of day and weather (single player).
static func _probe_clock(build: BuildMode) -> void:
	var game := build.game
	if build.mode != BuildSwitch.Mode.SPIELEN and game != null and game.host != null:
		if game.net == null:
			WeatherDesk.start_clock(game.host, build.map.environment, true)
