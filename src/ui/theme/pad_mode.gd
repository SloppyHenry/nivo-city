class_name PadMode
extends RefCounted
## Whether the UI shows the controller layout and in which button names
## (settings `controls.pad_hud` and `controls.prompts`, docs/concepts/CONTROLLER.md).


## true if prompts and HUD show the pad layout right now.
static func active() -> bool:
	match Settings.data.controls.pad_hud:
		ControlsSettings.HudMode.ALWAYS:
			return true
		ControlsSettings.HudMode.NEVER:
			return false
	return InputHint.pad_active


## The button family for the prompts: chosen in the settings or that of the pad in use.
static func family() -> PadDevice.Family:
	var prompts: int = Settings.data.controls.prompts
	if prompts == ControlsSettings.Prompts.AUTO:
		return PadDevice.active_family()
	return (prompts - 1) as PadDevice.Family


## [param xbox_text] in the names of the current family.
static func text(xbox_text: String) -> String:
	return PadGlyphs.translate(xbox_text, family())
