extends Node
## Sequence for [code]speicher.gd[/code].

const ROUNDS := 3
const REST_S := 60.0
const FIRST := {"modell": "car_roadster", "spoiler": "nc_lippe", "unterboden": "#ff2fd0"}
const SECOND := {"modell": "car_micro_city", "vinyl": 1}

var _world: Node
var _client: GameClient
var _spot: WorkshopSpot


func start() -> void:
	if not await _boot():
		print("SPEICHER FEHLER: Welt nicht bereit")
		return
	line("bereit")
	for i: int in 3:
		await _wait(REST_S)
		line("ruhe %d" % (i + 1))
	for i: int in ROUNDS:
		for k: int in 10:
			_spot._open()
			await _frames(4)
			_spot._close()
			await _frames(4)
		line("werkstatt 10x auf/zu %d" % (i + 1))
	await _turntable()
	for i: int in ROUNDS:
		for k: int in 6:
			await _tune(FIRST)
			await _tune(SECOND)
		line("autowechsel 12x %d" % (i + 1))
	await _wait(REST_S)
	line("ruhe danach")
	print("SPEICHER ENDE")


## All cars in the workshop, round by round.
func _turntable() -> void:
	_spot._open()
	await _frames(4)
	for i: int in ROUNDS:
		for k: int in _spot._ui._cars.types.size():
			_spot._ui.step_carousel(1)
			await _frames(3)
		line("alle Autos gezeigt %d" % (i + 1))
	_spot._close()
	await _frames(4)


func _boot() -> bool:
	for k: int in 6000:
		await _wait(0.05)
		_world = get_tree().current_scene
		if _world == null or not _world.has_node("Werkstatt") or WorldLoadScreen.is_active():
			continue
		_client = _world.get_node("GameClient")
		_spot = _world.get_node("Werkstatt")
		if _client.state.welcomed:
			await _wait(5.0)
			var host: Node = _world.find_children("*", "GameHost", true, false)[0]
			var core: ServerCore = host.server_core()
			core.record(GameMessage.LOCAL_PLAYER).wallet.cash = 90000
			return true
	return false


func _tune(plan: Dictionary) -> void:
	_client.request(
		func(id: int, me: String) -> Dictionary: return TuningMessage.tune(id, me, plan)
	)
	for k: int in 200:
		await get_tree().process_frame
		if _client.state.car_plan.get("modell") == plan["modell"]:
			break
	await _frames(3)


func _frames(n: int) -> void:
	for k: int in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Resident memory of the process in MB (Linux), engine memory, video memory and counts.
static func line(step: String) -> void:
	var rss := 0
	for row: String in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if row.begins_with("VmRSS:"):
			rss = int(row.trim_prefix("VmRSS:").strip_edges().get_slice(" ", 0)) / 1024
	var p := Performance
	print(
		(
			"SPEICHER %-24s %4d s  RSS %d MB  Engine %d MB  Video %d MB  Objekte %d  Ressourcen %d  Knoten %d  lose %d"
			% [
				step,
				Time.get_ticks_msec() / 1000,
				rss,
				int(p.get_monitor(p.MEMORY_STATIC) / 1048576.0),
				int(p.get_monitor(p.RENDER_VIDEO_MEM_USED) / 1048576.0),
				p.get_monitor(p.OBJECT_COUNT),
				p.get_monitor(p.OBJECT_RESOURCE_COUNT),
				p.get_monitor(p.OBJECT_NODE_COUNT),
				p.get_monitor(p.OBJECT_ORPHAN_NODE_COUNT),
			]
		)
	)
