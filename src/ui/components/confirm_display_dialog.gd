class_name ConfirmDisplayDialog
extends PanelContainer
## „Anzeige beibehalten?“ mit Countdown; ohne Bestätigung wird zurückgesetzt.
##
## Der Dialog läuft nur visuell; das Wiederherstellen der Einstellungen übernimmt
## der Aufrufer (DisplayTab), der sich vorher eine Kopie der Werte merkt.

signal confirmed
signal reverted

const SECONDS: int = 10

@onready var _countdown: Label = %Countdown
@onready var _keep: NeonButton = %KeepButton
@onready var _revert: NeonButton = %RevertButton
@onready var _timer: Timer = %Timer

var _remaining: int = SECONDS


## Countdown starten, Signale verbinden und den Knopf „Beibehalten“ fokieren.
func _ready() -> void:
	_keep.pressed.connect(_on_keep)
	_revert.pressed.connect(_on_revert)
	_timer.timeout.connect(_on_tick)
	_update_text()
	_timer.start(1.0)
	_keep.grab_focus()


## Jede Sekunde herunterzählen; bei 0 den Countdown stoppen und zurückmelden.
func _on_tick() -> void:
	_remaining -= 1
	_update_text()
	if _remaining <= 0:
		_timer.stop()
		reverted.emit()


## Countdown-Text mit der verbleibenden Zahl füllen.
func _update_text() -> void:
	_countdown.text = "Zurücksetzen in %d …" % _remaining


## Nutzer will die Anzeige behalten: Uhr anhalten und bestätigen.
func _on_keep() -> void:
	_timer.stop()
	confirmed.emit()


## Nutzer will sofort zurücksetzen: Uhr anhalten und Rückmeldung geben.
func _on_revert() -> void:
	_timer.stop()
	reverted.emit()


## Öffentlicher Weg für „Esc“: dieselbe Rückmeldung wie über den Knopf.
func revert_now() -> void:
	_on_revert()
