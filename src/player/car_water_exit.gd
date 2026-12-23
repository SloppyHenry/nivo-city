class_name CarWaterExit
extends Node
## Gets the driver out of a car whose engine died in deep water ([CarWater]): the figure
## swims from there; the car comes back to the shore by itself.

var _modes: PlayerModeSwitch
var _drive: DriveController


func setup(modes: PlayerModeSwitch, drive: DriveController) -> void:
	_modes = modes
	_drive = drive


func _physics_process(_delta: float) -> void:
	if _modes == null or _modes.mode != PlayerModeSwitch.Mode.AUTO:
		return
	var car := _drive.car
	if car != null and car.water != null and car.water.wants_out:
		_modes.leave_car()
