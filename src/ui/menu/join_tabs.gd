class_name JoinTabs
extends VBoxContainer
## "Beitreten" in [MultiplayerScreen]: tabs "Meine Server" (saved code servers, [FernStore]),
## "Internet" (code or address with port forwarding, public list) and "LAN" (mDNS + IP).

## The player wants to join [param address] (code, ID, IP or URL).
signal join_requested(address: String)

enum Tab { MINE, INTERNET, LAN }

const TAB_NAMES := ["Meine Server", "Internet", "LAN"]
const INTERNET_HELP := (
	"Einladungscode vom Host – klappt ohne Portfreigabe. "
	+ "Auch wss://… oder Host:Port mit Freigabe."
)
const LAN_HELP := (
	"Server im selben Netz erscheinen von selbst. "
	+ "Sonst die IP des Servers eintragen, bei Bedarf mit :Port."
)

## Address field of the open tab (Internet or LAN); null on "Meine Server".
var address_edit: LineEdit
## "Beitreten" of the open tab; null on "Meine Server".
var join_button: Button
var tab_buttons: Array[Button] = []
var tab := Tab.MINE

var _page := VBoxContainer.new()
## Typed addresses per tab, kept while switching.
var _typed := {Tab.INTERNET: "", Tab.LAN: ""}
var _lan: LanScan
var _lan_rows: VBoxContainer
var _lan_ids: Array[String] = []
var _lan_timer: Timer


## [param previous] is the last joined address; it lands in the matching tab.
func _init(previous: String, port: int) -> void:
	add_theme_constant_override("separation", 3)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 3)
	var group := ButtonGroup.new()
	for i: int in TAB_NAMES.size():
		var b := Button.new()
		b.text = TAB_NAMES[i]
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(i))
		bar.add_child(b)
		tab_buttons.append(b)
	add_child(bar)
	_page.add_theme_constant_override("separation", 3)
	add_child(_page)
	var last := previous.strip_edges()
	if not last.is_empty():
		var home := ServerAddress.parse(last, port)
		var lan := home != null and ServerAddress.is_home_host(home.host) or LanScan.is_lan(last)
		_typed[Tab.LAN if lan and not FernAddress.is_fern(last) else Tab.INTERNET] = last
	show_tab(Tab.MINE)


## Shows the content of [param which] ([enum Tab]).
func show_tab(which: int) -> void:
	if address_edit != null and tab in _typed:
		_typed[tab] = address_edit.text
	_stop_lan()
	tab = which as Tab
	tab_buttons[which].button_pressed = true
	address_edit = null
	join_button = null
	for c: Node in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	match tab:
		Tab.MINE:
			_build_mine()
		Tab.INTERNET:
			_build_address(INTERNET_HELP, "NIVO-7K3Q-M9XA")
			var more := Button.new()
			more.text = "Öffentliche Server …"
			more.pressed.connect(_on_browse)
			_page.add_child(more)
		Tab.LAN:
			_page.add_child(_help(LAN_HELP))
			_lan_rows = VBoxContainer.new()
			_lan_rows.add_theme_constant_override("separation", 3)
			_page.add_child(_lan_rows)
			_build_address("", "192.168.1.5")
			_start_lan()


func _build_mine() -> void:
	var entries := FernStore.servers()
	if entries.is_empty():
		_page.add_child(
			_help(
				"Noch keine. Server landen hier, sobald ein Beitritt über Internet einmal klappt."
			)
		)
		return
	for i: int in entries.size():
		var entry := entries[i]
		var row := HBoxContainer.new()
		var b := Button.new()
		b.text = MyServers.line(entry, null)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: join_requested.emit(str(entry["id"])))
		row.add_child(b)
		var drop := Button.new()
		drop.text = "Vergessen"
		drop.pressed.connect(
			func() -> void:
				FernStore.forget(str(entry["id"]))
				show_tab(Tab.MINE)
		)
		row.add_child(drop)
		_page.add_child(row)
		if i < MyServers.MAX_LOOKUPS:
			_look_up(entry, b)


func _build_address(help: String, placeholder: String) -> void:
	if not help.is_empty():
		_page.add_child(_help(help))
	address_edit = LineEdit.new()
	address_edit.text = str(_typed[tab])
	address_edit.placeholder_text = placeholder
	address_edit.max_length = NetworkSettings.MAX_ADDRESS
	PadKeyboard.attach(address_edit)
	address_edit.text_submitted.connect(func(t: String) -> void: join_requested.emit(t))
	_page.add_child(address_edit)
	join_button = Button.new()
	join_button.text = "Beitreten"
	join_button.pressed.connect(func() -> void: join_requested.emit(address_edit.text))
	_page.add_child(join_button)


func _help(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 240.0
	l.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	l.add_theme_font_size_override("font_size", UiFonts.SIZE_SMALL)
	return l


## Asks the coordinator whether a saved server is online (read only).
func _look_up(entry: Dictionary, b: Button) -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(
		func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			http.queue_free()
			if not is_instance_valid(b):
				return
			var data: Variant = JSON.parse_string(body.get_string_from_utf8())
			if result == HTTPRequest.RESULT_SUCCESS and code == 200 and data is Dictionary:
				b.text = MyServers.line(entry, data)
			elif code == 404:
				b.text = MyServers.line(entry, {"online": false})
	)
	var url := "%s/v1/aufloesen/%s" % [FernAddress.coordinator(), str(entry["id"]).uri_encode()]
	if http.request(url) != OK:
		http.queue_free()


func _start_lan() -> void:
	_lan = LanScan.new()
	_lan_ids = []
	var problem := _lan.start()
	if not problem.is_empty():
		_lan_rows.add_child(_help(problem))
		return
	_lan_timer = Timer.new()
	_lan_timer.wait_time = 1.0
	_lan_timer.timeout.connect(_show_lan)
	add_child(_lan_timer)
	_lan_timer.start()
	_lan_rows.add_child(_help("Suche im Netz …"))


func _show_lan() -> void:
	var found := _lan.servers()
	var ids: Array[String] = []
	for entry: Dictionary in found:
		ids.append(str(entry["adresse"]))
	if ids == _lan_ids:
		return
	_lan_ids = ids
	for c: Node in _lan_rows.get_children():
		c.queue_free()
	for entry: Dictionary in found:
		var b := Button.new()
		b.text = LanScan.line(entry)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: join_requested.emit(str(entry["adresse"])))
		_lan_rows.add_child(b)


func _stop_lan() -> void:
	if _lan != null:
		_lan.stop()
		_lan = null
	if _lan_timer != null:
		_lan_timer.queue_free()
		_lan_timer = null


func _exit_tree() -> void:
	_stop_lan()


## Public server list (without the home network, that is the LAN tab).
func _on_browse() -> void:
	var browser := ServerBrowser.new(false)
	browser.chosen.connect(
		func(address: String) -> void:
			browser.queue_free()
			join_requested.emit(address)
	)
	browser.closed.connect(browser.queue_free)
	add_child(browser)
