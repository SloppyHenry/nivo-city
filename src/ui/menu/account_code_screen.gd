class_name AccountCodeScreen
extends MenuScreen
## Codes from the admin service: "Forgot password" (ID → code by email →
## code and new password) and "Confirm email" (code from the mail, request again).

## Done: password changed or email confirmed.
signal done(result: Dictionary)

const HINT := "Tab oder ↑↓ Auswahl · Enter senden · Esc zurück"
const PAD_HINT := "Steuerkreuz Auswahl · A wählen und tippen · B zurück"
const SENT := "Falls es das Konto gibt, ist ein Code per E-Mail unterwegs (30 Minuten gültig)."

var kennung := LineEdit.new()
var code := LineEdit.new()
var password := LineEdit.new()
var repeat := LineEdit.new()
var status := Label.new()
var action: Button

var _url: String = ""
## "" = forgot password, otherwise the session for the confirmation.
var _session: String = ""
## Step when forgetting: false = request a code, true = set a new password.
var _has_code: bool = false
var _client: ServiceAccountClient
## Central accounts: reset at the coordinator.
var _coordinator: bool = false


static func reset(url: String, login_name: String, central := false) -> AccountCodeScreen:
	var s := AccountCodeScreen.new("PASSWORT VERGESSEN")
	s._url = url
	s._coordinator = central
	s.kennung.text = login_name.strip_edges()
	return s


## Nivo account: confirm the e-mail address of [param nick] with the code from the mail.
static func confirm_central(url: String, nick: String) -> AccountCodeScreen:
	var s := confirm(url, nick)
	s._coordinator = true
	return s


static func confirm(url: String, session: String) -> AccountCodeScreen:
	var s := AccountCodeScreen.new("E-MAIL BESTÄTIGEN")
	s._url = url
	s._session = session
	return s


func _init(title_text: String = "") -> void:
	super._init(title_text, HINT, PAD_HINT)
	name = "AccountCodeScreen"
	limit_height(240.0)


func _ready() -> void:
	_add(kennung, "Nickname oder E-Mail", AccountRules.MAX_EMAIL)
	_add(code, "Code aus der E-Mail", 9 if _coordinator else 6)
	_add(password, "Neues Passwort", AccountRules.MAX_PASSWORD, true)
	_add(repeat, "Neues Passwort bestätigen", AccountRules.MAX_PASSWORD, true)
	action = add_button("Senden", _on_action)
	if not _session.is_empty():
		add_button("Code neu senden", _on_resend)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x = 240.0
	status.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	list.add_child(status)
	_show_step()


func _add(edit: LineEdit, label: String, length: int, secret := false) -> void:
	var caption := Label.new()
	caption.text = label
	caption.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	list.add_child(caption)
	edit.max_length = length
	edit.secret = secret
	edit.text_submitted.connect(func(_t: String) -> void: _on_action())
	var digits := "-" + FernAddress.CODE_CHARS if _coordinator else "0123456789"
	PadKeyboard.attach(edit, digits if edit == code else "")
	list.add_child(edit)


## Sichtbare Felder je Schritt.
func _show_step() -> void:
	var resetting := _session.is_empty()
	_set_shown(kennung, resetting and not _has_code)
	_set_shown(code, not resetting or _has_code)
	_set_shown(password, resetting and _has_code)
	_set_shown(repeat, resetting and _has_code)
	action.text = "Code anfordern" if resetting and not _has_code else "Senden"
	var first := kennung if resetting and not _has_code else code
	if is_inside_tree():
		first.grab_focus()


func _set_shown(edit: LineEdit, shown: bool) -> void:
	edit.visible = shown
	var i := edit.get_index()
	(list.get_child(i - 1) as Control).visible = shown


func _on_action() -> void:
	if _client != null:
		return
	if not _session.is_empty():
		_send("bestaetigen", {"sitzung": _session, "code": code.text.strip_edges()})
	elif not _has_code:
		_send("vergessen", {"kennung": kennung.text.strip_edges()})
	elif password.text != repeat.text:
		status.text = "Die Passwörter stimmen nicht überein."
	else:
		var body := {"kennung": kennung.text.strip_edges(), "code": code.text.strip_edges()}
		body["passwort"] = password.text
		_send("passwort_neu", body)


func _on_resend() -> void:
	if _client == null:
		_send("code_neu", {"sitzung": _session})


func _send(path: String, body: Dictionary) -> void:
	_client = ServiceAccountClient.new()
	_client.coordinator = _coordinator
	add_child(_client)
	var refused := _client.open(_url)
	if not refused.is_empty() and path == "passwort_neu":
		_finish({"feld": "", "text": refused}, path)
		return
	_client.finished.connect(_finish.bind(path))
	status.text = "Einen Moment …"
	_client.call_api(path, body)


func _finish(result: Dictionary, path: String) -> void:
	_client.queue_free()
	_client = null
	if result.has("feld"):
		status.text = str(result["text"])
		return
	match path:
		"vergessen":
			_has_code = true
			status.text = SENT
			_show_step()
		"code_neu":
			status.text = "Neuer Code ist unterwegs."
		_:
			password.text = ""
			repeat.text = ""
			done.emit(result)
