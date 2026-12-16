class_name MultiplayerScreen
extends MenuScreen
## "Multiplayer": name, look and joining ([JoinTabs]). Hosting is done by the server
## app (`nivo-city-server`), not from the game. "Join" first asks the server, looks for
## the matching own map and otherwise downloads it.
## The inputs are stored in the settings (section `network`).

## Joining is possible; [param dir] is the own folder of the server's map.
signal join_ready(dir: String)

const HINT := "Tab oder ↑↓ Auswahl · Esc zurück"
const PAD_HINT := "Steuerkreuz Auswahl · A wählen und tippen · B zurück"

var name_edit: LineEdit
var look_button: Button
var tabs: JoinTabs
## Open character editor; otherwise null.
var look_editor: AvatarEditor
var status := Label.new()

var _probe: JoinProbe
var _login: LoginScreen

## Login at the server being joined ([method apply_to_context] takes it over).
static var account: Dictionary = {}


func _init() -> void:
	super._init("MEHRSPIELER", HINT, PAD_HINT)
	name = "MultiplayerScreen"
	set_list_width(300.0)
	limit_height(285.0)


func _ready() -> void:
	var net: NetworkSettings = Settings.data.network
	name_edit = _field("Name", net.player_name, PlayerName.MAX_LENGTH, PlayerName.ALLOWED)
	look_button = add_button("Aussehen …", _on_look)
	var caption := Label.new()
	caption.text = "BEITRETEN"
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(caption)
	tabs = JoinTabs.new(net.address, net.port)
	tabs.join_requested.connect(join)
	list.add_child(tabs)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 240.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	name_edit.grab_focus()


static func apply_to_context(mode: GameContext.Net) -> void:
	var net: NetworkSettings = Settings.data.network
	GameContext.reset()
	GameContext.net_mode = mode
	GameContext.net_name = net.player_name
	GameContext.net_address = net.address
	GameContext.net_port = net.port
	GameContext.net_account = account
	var avatar := AvatarStore.avatar()
	if not avatar.is_empty():
		GameContext.pending_profile = {"name": net.player_name, "avatar": avatar}


## "" if the inputs are usable, otherwise the reason.
static func input_problem(player_name: String) -> String:
	return PlayerName.problem(player_name)


func _field(label: String, value: String, length: int, allowed: String = "") -> LineEdit:
	var caption := Label.new()
	caption.text = label
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(caption)
	var edit := LineEdit.new()
	edit.text = value
	edit.max_length = length
	PadKeyboard.attach(edit, allowed)
	list.add_child(edit)
	return edit


## Validates and saves the inputs; false with a message if they are unusable.
func _store(address: String) -> bool:
	var problem := input_problem(name_edit.text)
	status.text = problem
	if not problem.is_empty():
		return false
	var net: NetworkSettings = Settings.data.network
	net.player_name = name_edit.text.strip_edges()
	net.address = address
	Settings.commit(&"network")
	Settings.save()
	return true


## Picks the figure for multiplayer; the name comes from the field above.
func _on_look() -> void:
	if _probe != null or not _store(Settings.data.network.address):
		return
	var name_now: String = Settings.data.network.player_name
	look_editor = AvatarEditor.new(NewGameFlow.suggestion(), name_now, true, "Übernehmen")
	look_editor.confirmed.connect(
		func(player_name: String, avatar: Dictionary) -> void:
			AvatarStore.save(player_name, avatar)
			_close_look()
	)
	look_editor.cancelled.connect(_close_look)
	add_child(look_editor)


func _close_look() -> void:
	look_editor.queue_free()
	look_editor = null
	look_button.grab_focus()


func _on_join() -> void:
	if tabs.address_edit != null:
		join(tabs.address_edit.text)


## Joins [param address] (code, ID, IP or URL).
func join(address: String) -> void:
	if address.strip_edges().is_empty():
		status.text = "Bitte eine Adresse eintragen."
		return
	if _probe != null or not _store(address.strip_edges()):
		return
	var net: NetworkSettings = Settings.data.network
	var to := ServerAddress.parse(net.address, net.port)
	account = SessionStore.read(to.key()) if to != null else {}
	if account.is_empty():
		_ask_login(net)
		return
	_continue_join(net)


func _continue_join(net: NetworkSettings) -> void:
	status.text = "Frage %s …" % net.address
	_probe = JoinProbe.new()
	_probe.answered.connect(_on_answer)
	_probe.failed.connect(_on_failed)
	_probe.progressed.connect(_on_progress)
	add_child(_probe)
	_probe.ask(NetDial.dial(net.address, net.port), str(account["konto"]), net.address)


## Without a remembered session, log in first: the server says in its info response whether its
## admin service manages the accounts (`konten_url`); then the login goes there.
func _ask_login(net: NetworkSettings) -> void:
	status.text = "Frage %s …" % net.address
	var probe := ServerPing.new()
	add_child(probe)
	probe.answered.connect(func(msg: Dictionary) -> void: _open_login(net, msg))
	probe.failed.connect(
		func() -> void:
			if not _ask_access(net):
				status.text = NetLink.NO_ANSWER
	)
	probe.measured.connect(func(_ms: int) -> void: probe.queue_free())
	probe.failed.connect(probe.queue_free)
	probe.ping_port(net.address, net.port)


## [param info] is the server's info response: `koordinator` (central accounts, token for
## `konten_ziel`), otherwise `konten_url` (admin service) or nothing (accounts on the game server).
func _open_login(net: NetworkSettings, info: Dictionary) -> void:
	status.text = ""
	var central := str(info.get("koordinator", ""))
	var url := str(info.get("konten_url", ""))
	if not central.is_empty():
		var server := str(info.get("konten_ziel", ""))
		_login = LoginScreen.central(central, server, net.address, net.port)
		url = ""
	elif url.is_empty():
		_login = LoginScreen.remote(net.address, net.port)
	else:
		_login = LoginScreen.service(url, net.address, net.port)
	_login.signed_in.connect(
		func(result: Dictionary) -> void:
			_close_login()
			account = result
			_after_login(net, url)
	)
	_login.closed.connect(_close_login)
	add_child(_login)


## With the admin service the email must be confirmed first (if the server wants that).
func _after_login(net: NetworkSettings, url: String) -> void:
	if url.is_empty() or account.get("bestaetigt", true):
		_continue_join(net)
		return
	var screen := AccountCodeScreen.confirm(url, str(account["sitzung"]))
	screen.done.connect(
		func(_r: Dictionary) -> void:
			screen.queue_free()
			_continue_join(net)
	)
	screen.closed.connect(screen.queue_free)
	add_child(screen)


func _close_login() -> void:
	if _login != null:
		_login.queue_free()
		_login = null
		if is_instance_valid(tabs.join_button):
			tabs.join_button.grab_focus()


func _on_answer(map: Dictionary, dir: String) -> void:
	_drop_probe()
	status.text = "Lade „%s“ …" % str(map.get("name", ""))
	join_ready.emit(dir)


func _on_progress(ratio: float) -> void:
	status.text = "Karte wird vom Server geladen … %d %%" % roundi(ratio * 100.0)


func _on_failed(text: String) -> void:
	_drop_probe()
	if not _ask_access(Settings.data.network):
		status.text = text


## Server code rejected: shows the access dialog for a server password, otherwise the reason
## (e.g. lock after failed attempts). false if there was no rejection.
func _ask_access(net: NetworkSettings) -> bool:
	var denied := FernStore.take_denied(net.address)
	if denied.is_empty():
		return false
	if not str(denied.get("grund", "")) in ["passwort", "falsch"]:
		status.text = str(denied.get("text", ""))
		return true
	status.text = ""
	var dialog := AccessDialog.new("", str(denied.get("text", "")))
	dialog.submitted.connect(
		func(password: String) -> void:
			FernStore.set_password(net.address, password)
			dialog.queue_free()
			join(net.address)
	)
	dialog.closed.connect(dialog.queue_free)
	add_child(dialog)
	return true


## The probe may still send its goodbye before the node disappears.
func _drop_probe() -> void:
	if _probe != null:
		_probe.queue_free()
		_probe = null
