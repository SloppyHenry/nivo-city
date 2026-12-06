extends "res://tests/test_case.gd"
## Download a map from the server: pieces, checks, storage without overwriting, limits in the hub.

const ROOT := "user://test_serverkarten"

var _share: MapShare


func before_each() -> void:
	_clear()
	MapLibrary.root = ROOT
	_share = MapShare.load_dir(MapSource.NEONTAL_DIR)


func after_each() -> void:
	_clear()
	MapLibrary.root = MapStore.USER_ROOT


func _clear() -> void:
	MapLibrary.root = ROOT
	for entry: Dictionary in MapLibrary.list():
		MapLibrary.delete_map(str(entry["id"]))
	DirAccess.remove_absolute(ROOT)


func _part(index: int) -> Dictionary:
	var request := MapMessage.request(index + 1, "anna", index)
	return GameMessage.decode(GameMessage.encode(_share.reply(request)))


func _fetch() -> MapDownload:
	var download := MapDownload.new(_share.checksum, "haus")
	while not download.done():
		download.accept(_part(download.next))
	return download


func test_map_arrives_unchanged_and_marked() -> void:
	assert_true(_share.parts() >= 1)
	var download := _fetch()
	assert_eq(download.error, "")
	assert_true(download.dir.begins_with(ROOT + "/server_"))
	assert_eq(SaveGame.map_checksum(download.dir), _share.checksum)
	assert_true(FileAccess.file_exists(download.dir.path_join(MapDownload.MARKER)))
	assert_true(str(MapLibrary.list()[0]["name"]).ends_with("(vom Server)"))


func test_nothing_is_overwritten() -> void:
	var first := _fetch()
	var second := _fetch()
	assert_true(first.dir != second.dir)
	assert_eq(MapLibrary.list().size(), 2)


func test_wrong_checksum_is_refused() -> void:
	var download := MapDownload.new("0".repeat(64))
	download.accept(_part(0))
	assert_true(not download.error.is_empty())
	var forged := MapDownload.new(_share.checksum)
	while not forged.done():
		var part := _part(forged.next)
		part["groesse"] = int(part["groesse"]) - 1
		forged.accept(part)
	assert_true(forged.error.contains("Prüfsumme"), forged.error)
	assert_eq(MapLibrary.list().size(), 0)


func test_size_limits() -> void:
	for change: Array in [["groesse", MapData.MAX_BYTES + 1], ["teile", 100000], ["teile", 0]]:
		var download := MapDownload.new(_share.checksum)
		var part := _part(0)
		part[change[0]] = change[1]
		download.accept(part)
		assert_true(download.error.contains("groß"), str(change))


func test_server_serves_before_hello_and_checks_the_index() -> void:
	var core := ServerCore.new()
	var ask := MapMessage.request(1, "anna", 0)
	assert_eq(core.handle(ask)[0]["typ"], "fehler", "ohne Weitergabe")
	core.map_share = _share
	assert_eq(core.handle(ask)[0]["typ"], "karte_stueck")
	var beyond := MapMessage.request(2, "anna", _share.parts())
	assert_eq(core.handle(beyond)[0]["typ"], "fehler")


func test_download_extends_the_hello_time_but_not_forever() -> void:
	var frame: Array[int] = [1]
	var core := ServerCore.new()
	core.map_share = _share
	var hub := ServerHub.new(core)
	var ends := LocalLink.pair(func() -> int: return frame[0])
	hub.add_guest(ends[1])
	var seconds := 0
	for i: int in _share.parts() * 2 + 20:
		ends[0].send_request(MapMessage.request(i, "anna", 0))
		frame[0] += 1
		hub.tick(1.0)
		ends[0].poll()
		if hub.players().is_empty() and hub._peers.is_empty():
			break
		seconds += 1
	assert_true(seconds > ServerHub.HELLO_SECONDS, str(seconds))
	assert_true(seconds <= _share.parts() * 2 + ServerHub.HELLO_SECONDS + 2, str(seconds))


func test_probe_downloads_over_the_link() -> void:
	var frame: Array[int] = [1]
	var core := ServerCore.new()
	core.map_share = _share
	core.map_info = {"name": "Fern", "pruefsumme": "f".repeat(64)}
	_share.checksum = "f".repeat(64)
	var hub := ServerHub.new(core)
	var ends := LocalLink.pair(func() -> int: return frame[0])
	hub.add_guest(ends[1])
	var probe := JoinProbe.new()
	var reasons: Array[String] = []
	probe.failed.connect(func(text: String) -> void: reasons.append(text))
	probe.ask(ends[0], "Anna")
	for i: int in _share.parts() * 8 + 20:
		frame[0] += 1
		hub.tick(0.1)
		probe._process(0.1)
	assert_true(reasons.size() == 1 and reasons[0].contains("Prüfsumme"), str(reasons))
	probe.free()
