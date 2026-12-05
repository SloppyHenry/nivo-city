class_name MultiplayerScreen
extends MenuScreen
## „Mehrspieler“: Name und Port; „Hosten“ führt zur Kartenwahl,
## „Beitreten“ fragt erst beim Server nach, sucht die passende eigene Karte und lädt sie
## sonst herunter.
## Die Eingaben stehen in den Einstellungen (Sektion `network`).

## Hosten mit den gespeicherten Angaben.
signal host_chosen
## Beitreten ist möglich; [param dir] ist der eigene Ordner der Karte des Servers.
signal join_ready(dir: String)

const HINT := "Tab oder ↑↓ Auswahl · Esc zurück"
const PAD_HINT := "Steuerkreuz Auswahl · A wählen und tippen · B zurück"

var name_edit: LineEdit
var port_edit: LineEdit
var address_edit: LineEdit
var host_button: Button
var join_button: Button
var look_button: Button
## Offener Charakter-Editor; sonst null.
var look_editor: AvatarEditor
var status := Label.new()

var _probe: JoinProbe
var _login: LoginScreen

## Anmeldung beim Server, dem beigetreten wird ([method apply_to_context] übernimmt sie).
static var account: Dictionary = {}


func _init() -> void:
	super._init("MEHRSPIELER", HINT, PAD_HINT)
	name = "MultiplayerScreen"
	limit_height(230.0)


func _ready() -> void:
	var net: NetworkSettings = Settings.data.network
	name_edit = _field("Name", net.player_name, PlayerName.MAX_LENGTH, PlayerName.ALLOWED)
	port_edit = _field("Port", str(net.port), 5, "0123456789")
	look_button = add_button("Aussehen …", _on_look)
	host_button = add_button("Hosten …", _on_host)
	address_edit = _field("Adresse zum Beitreten", net.address, NetworkSettings.MAX_ADDRESS)
	address_edit.placeholder_text = "NIVO-7K3Q-M9XA, 192.168.1.5 oder wss://…"
	address_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	join_button = add_button("Beitreten", _on_join)
	add_button("Server suchen …", _on_browse)
	add_button("Meine Server …", _on_my_servers)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 240.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	name_edit.grab_focus()


## Übernimmt die gespeicherten Angaben als Wunsch an die Welt.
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


## "" wenn die Eingaben taugen, sonst der Grund.
static func input_problem(player_name: String, port: String) -> String:
	var problem := PlayerName.problem(player_name)
	if not problem.is_empty():
		return problem
	var number := port.strip_edges().to_int()
	var ok := port.strip_edges().is_valid_int()
	if not ok or number < NetworkSettings.MIN_PORT or number > NetworkSettings.MAX_PORT:
		return (
			"Der Port liegt zwischen %d und %d."
			% [NetworkSettings.MIN_PORT, NetworkSettings.MAX_PORT]
		)
	return ""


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


## Eingaben prüfen und speichern; false mit Meldung, wenn sie nicht taugen.
func _store() -> bool:
	var problem := input_problem(name_edit.text, port_edit.text)
	status.text = problem
	if not problem.is_empty():
		return false
	var net: NetworkSettings = Settings.data.network
	net.player_name = name_edit.text.strip_edges()
	net.port = port_edit.text.strip_edges().to_int()
	net.address = address_edit.text
	Settings.commit(&"network")
	Settings.save()
	return true


## Öffentliche Serverliste; die Auswahl landet im Adressfeld.
func _on_browse() -> void:
	var browser := ServerBrowser.new()
	browser.chosen.connect(
		func(address: String) -> void:
			address_edit.text = address
			browser.queue_free()
			join_button.grab_focus()
	)
	browser.closed.connect(browser.queue_free)
	add_child(browser)


## Gespeicherte Server mit Code; die Auswahl (volle ID) landet im Adressfeld.
func _on_my_servers() -> void:
	var mine := MyServers.new()
	mine.chosen.connect(
		func(address: String) -> void:
			address_edit.text = address
			mine.queue_free()
			join_button.grab_focus()
	)
	mine.closed.connect(mine.queue_free)
	add_child(mine)


## Figur für den Mehrspieler wählen; der Name kommt aus dem Feld darüber.
func _on_look() -> void:
	if _probe != null or not _store():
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


func _on_host() -> void:
	if _probe == null and _store():
		host_chosen.emit()


func _on_join() -> void:
	if _probe != null or not _store():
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


## Ohne gemerkte Sitzung erst anmelden: Der Server sagt in der Auskunft, ob seine
## Verwaltung die Konten führt (`konten_url`), dann geht die Anmeldung dorthin.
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


## [param info] ist die Auskunft des Servers: `koordinator` (zentrale Konten, Token für
## `konten_ziel`), sonst `konten_url` (Verwaltung) oder nichts (Konten am Spielserver).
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


## Beim Verwaltungsdienst muss die E-Mail erst bestätigt sein (falls der Server das will).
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
		join_button.grab_focus()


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


## Server-Code abgelehnt: bei Serverpasswort den Zugangsdialog zeigen, sonst den Grund
## (z. B. Sperre nach Fehlversuchen). false, wenn es keine Ablehnung gab.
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
			_on_join()
	)
	dialog.closed.connect(dialog.queue_free)
	add_child(dialog)
	return true


## Die Frage darf noch ihren Abschied senden, bevor der Node verschwindet.
func _drop_probe() -> void:
	if _probe != null:
		_probe.queue_free()
		_probe = null
