class_name LoginScreen
extends MenuScreen
## Anmeldemaske: „Anmelden“ (Nick oder E-Mail, Passwort, Angemeldet bleiben) und
## „Registrieren“ (Nick, E-Mail, Passwort, Bestätigung). Fehler stehen direkt am Feld.
## Spricht über [AccountClient] mit dem Server bzw. dem eingebauten Server.

## Erfolgreich angemeldet: {konto, nick, sitzung, ablauf}.
signal signed_in(login: Dictionary)

const HINT := "Tab oder ↑↓ Auswahl · Enter senden"
const PAD_HINT := "Steuerkreuz Auswahl · A wählen und tippen"
const KEYS: Array[String] = ["kennung", "nick", "email", "passwort", "bestaetigung", "einladung"]

## true: B/Esc schließt die Maske (beim Beitreten); beim Start nicht.
var cancellable: bool = false
var register_mode: bool = false
var stay := CheckButton.new()
var submit: Button
var switch_button: Button
## „Passwort vergessen …“ (nur beim Verwaltungsdienst).
var forgot_button: Button
## Spiel-API des Verwaltungsdiensts; "" = Konten am Spielserver bzw. eingebaut.
var konten_url: String = ""
## Zentrale Konten: [member konten_url] ist der Koordinator, das Token gilt für [member target].
var coordinator: bool = false
var target: String = ""
## Registrieren beim Koordinator verlangt die Zustimmung zum Datenschutzhinweis.
var privacy := CheckBox.new()
var status := Label.new()
## Feld → LineEdit bzw. Fehler-Label.
var edits: Dictionary = {}
var errors: Dictionary = {}

var _server: String = SessionStore.LOCAL
var _service: AccountService
var _address: String = ""
var _port: int = 0
var _client: Node


## Gegen den eingebauten Server ([LocalAccounts]).
static func local() -> LoginScreen:
	var screen := LoginScreen.new()
	screen._service = LocalAccounts.service()
	return screen


## Gegen den Server [param address]:[param port] (Beitreten).
static func remote(address: String, port: int) -> LoginScreen:
	var screen := LoginScreen.new()
	screen._address = address
	screen._port = port
	var to := ServerAddress.parse(address, port)
	screen._server = to.key() if to != null else address
	screen.cancellable = true
	return screen


## Zentrale Konten beim Koordinator [param url]; das Token gilt für [param server].
static func central(url: String, server: String, address: String, port: int) -> LoginScreen:
	var screen := service(url, address, port)
	screen.coordinator = true
	screen.target = server
	return screen


## Gegen den Verwaltungsdienst unter [param url] (Server mit Verwaltung, G1e).
static func service(url: String, address: String, port: int) -> LoginScreen:
	var screen := remote(address, port)
	screen.konten_url = url
	return screen


func _init() -> void:
	super._init("ANMELDEN", HINT, PAD_HINT)
	name = "LoginScreen"
	limit_height(250.0)
	_build()


func _ready() -> void:
	show_mode(register_mode)
	if not _address.is_empty():
		var to := ServerAddress.parse(_address, _port)
		status.text = AccountClient.insecure(to) if to != null else ""
	if not konten_url.is_empty():
		status.text = ServiceAccountClient.insecure(konten_url)


func _build() -> void:
	_field("kennung", "Nickname oder E-Mail", AccountRules.MAX_EMAIL)
	_field("nick", "Nickname", PlayerName.MAX_LENGTH, PlayerName.ALLOWED)
	_field("email", "E-Mail", AccountRules.MAX_EMAIL)
	_field("passwort", "Passwort", AccountRules.MAX_PASSWORD, "", true)
	_field("bestaetigung", "Passwort bestätigen", AccountRules.MAX_PASSWORD, "", true)
	_field("einladung", "Einladungscode (falls nötig)", 64)
	stay.text = "Angemeldet bleiben"
	stay.button_pressed = true
	list.add_child(stay)
	privacy.text = "Datenschutzhinweis gelesen (Nivo-Konto)"
	privacy.tooltip_text = "Steht unter <Koordinator>/datenschutz"
	list.add_child(privacy)
	submit = add_button("Anmelden", _on_submit)
	switch_button = add_button(
		"Neues Konto anlegen …", func() -> void: show_mode(not register_mode)
	)
	forgot_button = add_button("Passwort vergessen …", _on_forgot)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 240.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	show_mode(false)


## Zwischen Anmelden und Registrieren wechseln.
func show_mode(registering: bool) -> void:
	register_mode = registering
	set_title("REGISTRIEREN" if registering else "ANMELDEN")
	for key: String in KEYS:
		var shown := key != "kennung" if registering else key in ["kennung", "passwort"]
		shown = shown and (key != "einladung" or (not konten_url.is_empty() and not coordinator))
		(edits[key] as LineEdit).get_parent().visible = shown
	privacy.visible = registering and coordinator
	privacy.tooltip_text = "%s/datenschutz" % konten_url.trim_suffix("/")
	submit.text = "Konto anlegen" if registering else "Anmelden"
	forgot_button.visible = not registering and not konten_url.is_empty()
	switch_button.text = "Ich habe schon ein Konto" if registering else "Neues Konto anlegen …"
	_clear_errors()
	if is_inside_tree():
		(edits["nick" if registering else "kennung"] as LineEdit).grab_focus()


## Fehler [param text] am Feld [param key] zeigen; unbekanntes Feld → Statuszeile.
func show_error(key: String, text: String) -> void:
	if errors.has(key):
		var label: Label = errors[key]
		label.text = text
		label.visible = not text.is_empty()
		if is_inside_tree():
			(edits[key] as LineEdit).grab_focus()
	else:
		status.text = text


func _on_submit() -> void:
	if _client != null:
		return
	_clear_errors()
	var problem := _local_problem()
	if not problem.is_empty():
		show_error(str(problem["feld"]), str(problem["text"]))
		return
	var refused := _open_client()
	if not refused.is_empty():
		_on_finished({"feld": "", "text": refused})
		return
	status.text = "Einen Moment …"
	_client.call(&"send", _request())


## Passender Client: Verwaltungsdienst, eingebauter Server oder Spielserver.
func _open_client() -> String:
	if not konten_url.is_empty():
		var web := ServiceAccountClient.new()
		web.coordinator = coordinator
		web.target = target
		_client = web
		add_child(web)
		web.finished.connect(_on_finished)
		return web.open(konten_url)
	var net := AccountClient.new()
	_client = net
	add_child(net)
	net.finished.connect(_on_finished)
	if _service != null:
		net.open_local(_service)
		return ""
	return net.open_remote(_address, _port)


func _on_forgot() -> void:
	var screen := AccountCodeScreen.reset(
		konten_url, (edits["kennung"] as LineEdit).text, coordinator
	)
	screen.closed.connect(screen.queue_free)
	screen.done.connect(
		func(_r: Dictionary) -> void:
			screen.queue_free()
			status.text = "Passwort geändert. Bitte neu anmelden."
	)
	add_child(screen)


## Prüfung vor dem Senden (dieselben Regeln wie am Server).
func _local_problem() -> Dictionary:
	var text := func(key: String) -> String: return (edits[key] as LineEdit).text
	if register_mode:
		var problem := AccountRules.registration_problem(
			text.call("nick"), text.call("email"), text.call("passwort"), text.call("bestaetigung")
		)
		if problem.is_empty() and coordinator and not privacy.button_pressed:
			return {"feld": "", "text": "Bitte den Datenschutzhinweis bestätigen."}
		return problem
	if str(text.call("kennung")).strip_edges().is_empty():
		return {"feld": "kennung", "text": "Bitte Nickname oder E-Mail angeben."}
	if str(text.call("passwort")).is_empty():
		return {"feld": "passwort", "text": "Bitte das Passwort eingeben."}
	return {}


func _request() -> Dictionary:
	var pw := (edits["passwort"] as LineEdit).text
	if not register_mode:
		return AccountMessage.login(1, (edits["kennung"] as LineEdit).text, pw, stay.button_pressed)
	var nick := (edits["nick"] as LineEdit).text
	var old_key := TokenStore.read(_server, PlayerName.id_of(nick))
	var email := (edits["email"] as LineEdit).text
	var msg := AccountMessage.register(1, nick, email, pw, stay.button_pressed, old_key)
	if coordinator:
		msg["datenschutz"] = privacy.button_pressed
	elif not konten_url.is_empty():
		msg["einladung"] = (edits["einladung"] as LineEdit).text.strip_edges()
	return msg


func _on_finished(result: Dictionary) -> void:
	if _client != null:
		_client.queue_free()
		_client = null
	if not result.has("konto") or result.has("feld"):
		status.text = ""
		show_error(str(result.get("feld", "")), str(result.get("text", "")))
		return
	for key: String in ["passwort", "bestaetigung"]:
		(edits[key] as LineEdit).text = ""
	if stay.button_pressed:
		SessionStore.store(_server, result)
	signed_in.emit(result)


func _field(key: String, label: String, length: int, allowed := "", secret := false) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	list.add_child(box)
	var caption := Label.new()
	caption.text = label
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	box.add_child(caption)
	var edit := LineEdit.new()
	edit.name = key
	edit.max_length = length
	edit.secret = secret
	edit.text_submitted.connect(func(_t: String) -> void: _on_submit())
	PadKeyboard.attach(edit, allowed)
	box.add_child(edit)
	var error := Label.new()
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error.custom_minimum_size.x = 240.0
	error.add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	error.visible = false
	box.add_child(error)
	edits[key] = edit
	errors[key] = error


func _clear_errors() -> void:
	for key: String in errors:
		(errors[key] as Label).visible = false
	status.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if cancellable:
		super._unhandled_input(event)
	elif visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
