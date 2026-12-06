class_name ConfirmDisplayDialog
extends PanelContainer
## "Keep display settings?" with a countdown; without confirmation they are reverted.
##
## The dialog is purely visual; restoring the settings is done by
## the caller (DisplayTab), which keeps a copy of the values beforehand.

signal confirmed
signal reverted

const SECONDS: int = 10

@onready var _countdown: Label = %Countdown
@onready var _keep: NeonButton = %KeepButton
@onready var _revert: NeonButton = %RevertButton
@onready var _timer: Timer = %Timer

var _remaining: int = SECONDS


## Starts the countdown, connects signals and focuses the "Keep" button.
func _ready() -> void:
	_keep.pressed.connect(_on_keep)
	_revert.pressed.connect(_on_revert)
	_timer.timeout.connect(_on_tick)
	_update_text()
	_timer.start(1.0)
	_keep.grab_focus()


## Counts down every second; at 0 stops the countdown and reports back.
func _on_tick() -> void:
	_remaining -= 1
	_update_text()
	if _remaining <= 0:
		_timer.stop()
		reverted.emit()


## Fills the countdown text with the remaining number.
func _update_text() -> void:
	_countdown.text = "Zurücksetzen in %d …" % _remaining


## The user wants to keep the display: stop the clock and confirm.
func _on_keep() -> void:
	_timer.stop()
	confirmed.emit()


## The user wants to revert right away: stop the clock and report back.
func _on_revert() -> void:
	_timer.stop()
	reverted.emit()


## Public path for "Esc": the same report as via the button.
func revert_now() -> void:
	_on_revert()
