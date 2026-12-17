class_name NivoAccountRow
extends RefCounted
## Line in [MultiplayerScreen]: "Signed in as …" with the device login ([CentralLogin]) and
## "Log out"; without one a hint that joining asks for the Nivo account.

signal logged_out

var label := Label.new()
var button: Button
var _screen: MenuScreen


func _init(screen: MenuScreen) -> void:
	_screen = screen
	label.add_theme_color_override("font_color", NeonPalette.UI_TEXT_DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 240.0
	screen.list.add_child(label)
	button = screen.add_button("Abmelden", log_out)
	refresh()


func refresh() -> void:
	var device := CentralLogin.read()
	button.visible = not device.is_empty()
	if device.is_empty():
		label.text = "Nivo-Konto: nicht angemeldet (Anmeldung beim Beitreten)"
	else:
		label.text = "Angemeldet als %s" % str(device["nick"])


## Ends the device login at the coordinator and forgets every central session here.
func log_out() -> void:
	var device := CentralLogin.read()
	if not device.is_empty():
		var web := ServiceAccountClient.new()
		_screen.add_child(web)
		web.open(str(device["koordinator"]))
		web.log_out(str(device["geraet"]))
		var wait := _screen.get_tree().create_timer(ServiceAccountClient.WAIT_SECONDS)
		wait.timeout.connect(web.queue_free)
	SessionStore.forget_central()
	refresh()
	logged_out.emit()
