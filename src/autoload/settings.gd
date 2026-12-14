extends Node
## Autoload "Settings": holds the settings as a data object, loads/saves them
## and applies each section through the appliers.
##
## Order: data first, then applying, then signals.

const SAVE_PATH: String = "user://settings.cfg"

signal changed(section: StringName)

var data: SettingsData = SettingsData.new()


## Reads the file and applies the settings to display and audio right away.
func _ready() -> void:
	UserDirMigration.run()
	load_settings()
	DisplayApplier.apply(data.display)
	AudioApplier.apply(data.audio)
	ControlsApplier.apply(data.controls)


## Loads the settings file; if it is missing, the defaults stay.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(SAVE_PATH)
	if err == OK:
		data = SettingsData.from_config(cfg)
	elif err == ERR_FILE_NOT_FOUND:
		data = SettingsData.new()
		# First start: graphics to match the hardware, saved right away.
		HardwareProbe.apply_first_start(data.graphics)
		PadDevice.apply_first_start(data.controls)
		if DisplayServer.get_name() != "headless":
			save()
	else:
		push_warning("Einstellungen unlesbar (%s), nutze Standardwerte" % error_string(err))
		data = SettingsData.new()


## Applies a section and forwards the event.
func commit(section: StringName) -> void:
	match section:
		&"display":
			DisplayApplier.apply(data.display)
		&"audio":
			AudioApplier.apply(data.audio)
		&"controls":
			ControlsApplier.apply(data.controls)
		&"graphics", &"network":
			pass
		_:
			push_warning("Unbekannte Einstellungs-Sektion %s" % String(section))
			return
	changed.emit(section)
	EventBus.settings_applied.emit()


## Writes all sections to the settings file.
func save() -> void:
	var err: Error = data.to_config().save(SAVE_PATH)
	if err != OK:
		push_warning("Speichern der Einstellungen fehlgeschlagen: %s" % error_string(err))


## Mutes sound on focus loss and reapplies it when focus returns.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and data.audio.mute_unfocused:
		AudioApplier.set_focus_muted(true, data.audio.master)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioApplier.apply(data.audio)
