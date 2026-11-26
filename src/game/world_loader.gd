class_name WorldLoader
extends Node
## Führt den Ladebildschirm bis zum spielbaren Bild: wartet, bis die Welt vollständig steht
## (Möbel, Schilder, Spurnetz, Autos, Bürger:innen, Straßenkacheln, Gelände), wärmt die
## Shader vor und gibt erst nach [constant STABLE_FRAMES] ruhigen Bildern frei.

## Frame-Zeit (ms), unter der ein Bild als ruhig gilt.
const STABLE_MS := 20.0
const STABLE_FRAMES := 40
## Spätestens nach so vielen ms wird trotzdem freigegeben.
const SETTLE_LIMIT_MS := 8000
const BUILD_LIMIT_MS := 60000
## Arbeitszeit je Bild hinter dem Ladebildschirm (ms).
const BUDGET_MS := 50

var screen: WorldLoadScreen


## Bauen → Spielen hinter dem Ladebildschirm; ohne Fenster sofort.
static func play(build: BuildMode) -> void:
	if (
		DisplayServer.get_name() == "headless"
		or build.mode == BuildSwitch.Mode.SPIELEN
		or WorldLoadScreen.is_active()
	):
		build.enter_play()
		return
	var on_screen := WorldLoadScreen.open(build.get_tree().root)
	var loader := WorldLoader.new()
	loader.screen = on_screen
	on_screen.add_child(loader)
	loader._switch_to_play(build)


## Hängt einen Lauf an [param on_screen]; endet mit [method WorldLoadScreen.finish].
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
		await _warm_up(build)
		await _settle()
	screen.finish()


func _switch_to_play(build: BuildMode) -> void:
	screen.report("Spurnetz und Verkehr", 0.2)
	await get_tree().process_frame
	build.enter_play()
	await _finish_world(build)
	await _settle()
	screen.finish()


## Wartet auf die neue Szene und das Ende des Bau-Modus-Aufbaus.
func _wait_for_build() -> BuildMode:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < BUILD_LIMIT_MS:
		var scene := get_tree().current_scene
		var build := (null if scene == null else scene.get_node_or_null("BuildMode")) as BuildMode
		if build != null and build.game != null:
			return build
		await get_tree().process_frame
	push_error("WorldLoader: Welt wurde nicht fertig")
	return null


## Arbeitet alles ab, was sonst nach dem ersten Bild nachkäme. Das 3D-Bild ruht dabei
## (spart die halbe Zeit); je Bild laufen viele Schritte bis [constant BUDGET_MS].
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
	# Spät erzeugte Autos und Bürger:innen ruhen im Bauen wie alle anderen.
	BuildPlayer.set_processing(build.mode == BuildSwitch.Mode.SPIELEN, life, [])


## Ein Bild lang arbeiten; true, wenn nichts mehr offen ist.
static func _work(build: BuildMode, life: CityLife) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < BUDGET_MS:
		# Erst das Gelände: dessen Straßennetz ersetzt Ampeln und Verkehr, einmal statt zweimal.
		if not _settle_build(build):
			OS.delay_msec(1)
			continue
		build.roads.rebuild_life()
		if life.pending_units() > 0:
			life.finish_step()
		else:
			return true
	return false


## Neues Spiel / Spiel laden: die Sitzung wechselt ins Spielen, sobald alles steht.
func _enter_game(build: BuildMode) -> void:
	if not GameContext.play_only:
		return
	screen.set_step("Spielstart", 0.86)
	var t0 := Time.get_ticks_msec()
	while build.game.is_booting() and Time.get_ticks_msec() - t0 < SETTLE_LIMIT_MS:
		await get_tree().process_frame
	# Der Wechsel ins Spielen kann Verkehr neu verteilen.
	await _finish_world(build)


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


## Erst freigeben, wenn die Bilder ruhig laufen.
func _settle() -> void:
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var calm := 0
	while calm < STABLE_FRAMES and Time.get_ticks_msec() - t0 < SETTLE_LIMIT_MS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		calm = calm + 1 if float(now - last) / 1000.0 < STABLE_MS else 0
		last = now
		screen.set_step("Bildrate wird geprüft", lerpf(0.96, 0.99, float(calm) / STABLE_FRAMES))


static func _life(build: BuildMode) -> CityLife:
	return build.get_parent().get_node("PixelViewport/SubViewport/Scene3D/CityLife") as CityLife


## Hintergrundaufgaben des Bau-Modus weitertreiben; true, wenn alles steht.
static func _settle_build(build: BuildMode) -> bool:
	build.roads.process()
	build.terrain.process()
	return build.roads.is_settled() and not build.terrain.is_busy()


## Mitte der Aufwärm-Kreise: Spielerauto, sonst Ziel der Kamera.
static func _focus_point(build: BuildMode) -> Vector3:
	var drive := build.get_parent().get_node("DriveController") as DriveController
	if build.mode == BuildSwitch.Mode.SPIELEN and drive.car != null:
		return drive.car.global_position
	var at := build.cam.target
	return Vector3(at.x, 0.0, at.y)
