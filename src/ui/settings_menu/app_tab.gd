class_name AppTab
extends VBoxContainer
## "Handy-App" tab: "Laden" leads to the NivOS download page; "Koppeln" pairs the app with
## the Nivo account (only when logged in, [CentralLogin]): the app then follows the player
## into every game. The key pairing of the running local game ([HandyHost]) stays folded
## away as the fallback for games without internet.

## Download page; it picks the store by the phone's system.
const PAGE := "https://www.nivo-game.de/app"
## Pixels per QR module and light border in modules (the scanner needs 4).
const MODULE_PX := 2
const QUIET := 4
const NO_GAME := "Nur im laufenden Spiel: koppelt das Handy mit diesem Spiel, auch ohne Internet."
const PAIR_HINT := "Nur ohne Internet nötig. Wer diesen Code hat, spielt als du: nicht teilen."
const SIGNED_OUT := "Melde dich zuerst mit deinem Nivo-Konto an. Dann erscheint hier der Code."
const ACCOUNT_HINT := "In NivOS scannen. Einmal gekoppelt, folgt die App dir in jedes Spiel."

var _pair_code: TextureRect
var _pair_text: Label
var _renew: Button
var _shown_link: String = ""
## Pairing with the Nivo account (first choice).
var _account_code: TextureRect
var _account_text: Label
var _login_button: Button
var _offline_button: Button
var _offline: VBoxContainer
## Device token the shown code belongs to and when it lapses (Unix seconds).
var _code_for: String = ""
var _code_until: float = 0.0
var _asking: bool = false


## Builds the codes; they follow login and game ([method _process]).
func _ready() -> void:
	add_theme_constant_override("separation", 16)
	var intro := Label.new()
	intro.text = "NivOS, die Handy-App zu Nivo City: Codes mit der Handykamera scannen."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(intro)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	var download := _column(row, "1. App laden")
	var code := _code_rect()
	code.texture = ImageTexture.create_from_image(image(PAGE))
	download.add_child(code)
	download.add_child(_dim(PAGE))
	var account := _column(row, "2. Mit deinem Nivo-Konto koppeln")
	_account_code = _code_rect()
	account.add_child(_account_code)
	_account_text = _wrapped(account)
	_login_button = Button.new()
	_login_button.text = "Anmelden …"
	_login_button.pressed.connect(_on_login)
	account.add_child(_login_button)
	_build_offline()
	_refresh()


## The key pairing of the running game, folded away: only for games without internet.
func _build_offline() -> void:
	_offline_button = Button.new()
	_offline_button.text = "Ohne Internet koppeln …"
	_offline_button.pressed.connect(func() -> void: _offline.visible = not _offline.visible)
	add_child(_offline_button)
	_offline = _column(self, "Notlösung: mit diesem Spiel koppeln (ohne Internet)")
	_offline.visible = false
	_pair_code = _code_rect()
	_offline.add_child(_pair_code)
	_pair_text = _wrapped(_offline)
	_renew = Button.new()
	_renew.text = "Neuen Code erzeugen (alte Handys abmelden)"
	_renew.pressed.connect(_on_renew)
	_offline.add_child(_renew)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_refresh()


func _refresh() -> void:
	_refresh_account()
	var host := HandyHost.active
	var link := "" if host == null else host.pairing_link()
	_renew.visible = host != null
	if link.is_empty():
		_pair_code.texture = null
		_pair_text.text = NO_GAME if host == null or host.problem.is_empty() else host.problem
		_shown_link = ""
		return
	if link != _shown_link:
		_shown_link = link
		_pair_code.texture = ImageTexture.create_from_image(image(link))
	var count := host.phone_count()
	_pair_text.text = PAIR_HINT + ("\nVerbunden: %d Handy(s)" % count if count > 0 else "")


## Without a Nivo account no code at all; with one a fresh code from the coordinator.
func _refresh_account() -> void:
	var device := CentralLogin.read()
	_login_button.visible = device.is_empty()
	if device.is_empty():
		_account_code.texture = null
		_account_text.text = SIGNED_OUT
		_code_for = ""
		return
	var now := Time.get_unix_time_from_system()
	if _asking or (_code_for == str(device["geraet"]) and now < _code_until - 15.0):
		return
	_asking = true
	_account_text.text = "Code wird geholt …"
	var web := ServiceAccountClient.new()
	add_child(web)
	web.open(str(device["koordinator"]))
	web.finished.connect(_on_code.bind(web, str(device["geraet"])))
	web.post_raw("konto/kopplung/neu", {"geraet_token": device["geraet"]})


func _on_code(result: Dictionary, web: Node, device: String) -> void:
	web.queue_free()
	_asking = false
	_code_for = device
	if not result.has("link"):
		_account_code.texture = null
		_account_text.text = str(result.get("text", "Koordinator nicht erreichbar."))
		_code_until = Time.get_unix_time_from_system() + 30.0  # try again later
		return
	_code_until = float(result.get("bis", 0))
	_account_code.texture = ImageTexture.create_from_image(image(str(result["link"])))
	var until := Time.get_time_string_from_unix_time(int(_code_until)).left(5)
	_account_text.text = "%s\nGilt bis %s (UTC), dann kommt ein neuer." % [ACCOUNT_HINT, until]


func _on_login() -> void:
	var login := LoginScreen.central(FernAddress.coordinator(), "", "", 0)
	login.signed_in.connect(
		func(_r: Dictionary) -> void:
			login.queue_free()
			if HandyHost.active != null:
				HandyHost.active.refresh_account()
	)
	login.closed.connect(login.queue_free)
	get_tree().root.add_child(login)


func _on_renew() -> void:
	if HandyHost.active != null:
		HandyHost.active.new_pairing()
		_refresh()


func _wrapped(parent: Control) -> Label:
	var l := _dim("")
	l.custom_minimum_size.x = 260
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _column(parent: Control, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var head := Label.new()
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	parent.add_child(col)
	return col


func _code_rect() -> TextureRect:
	var r := TextureRect.new()
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return r


func _dim(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	return l


## The tab has no settings: no first control.
func first_focus() -> Control:
	return null


## QR image of [param text]: dark modules on light ground with the quiet border.
static func image(text: String, module_px: int = MODULE_PX, quiet: int = QUIET) -> Image:
	var grid: PackedByteArray = QrCodeNative.modules(text)
	var side := int(sqrt(float(grid.size())))
	var px := (side + quiet * 2) * module_px
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGB8)
	img.fill(NeonPalette.UI_TEXT)
	for i: int in grid.size():
		if grid[i] == 1:
			var x := (i % side + quiet) * module_px
			var y := (i / side + quiet) * module_px
			img.fill_rect(Rect2i(x, y, module_px, module_px), NeonPalette.NIGHT_SKY)
	return img
