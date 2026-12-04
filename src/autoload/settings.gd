extends Node
## Autoload "Settings": hält die Einstellungen als Datenobjekt, lädt/speichert sie
## und wendet die jeweilige Sektion über die Applier an.
##
## Reihenfolge: erst die Daten, dann das Anwenden, dann die Signale.

const SAVE_PATH: String = "user://settings.cfg"

signal changed(section: StringName)

var data: SettingsData = SettingsData.new()


## Liest die Datei und legt die Einstellungen sofort auf Display und Audio an.
func _ready() -> void:
	UserDirMigration.run()
	load_settings()
	DisplayApplier.apply(data.display)
	AudioApplier.apply(data.audio)


## Lädt die Einstellungsdatei; fehlt sie, bleiben die Standardwerte stehen.
func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(SAVE_PATH)
	if err == OK:
		data = SettingsData.from_config(cfg)
	elif err == ERR_FILE_NOT_FOUND:
		data = SettingsData.new()
	else:
		push_warning("Einstellungen unlesbar (%s), nutze Standardwerte" % error_string(err))
		data = SettingsData.new()


## Wendet eine Sektion an und gibt das Ereignis weiter.
func commit(section: StringName) -> void:
	match section:
		&"display":
			DisplayApplier.apply(data.display)
		&"audio":
			AudioApplier.apply(data.audio)
		&"graphics", &"network", &"controls":
			pass
		_:
			push_warning("Unbekannte Einstellungs-Sektion %s" % String(section))
			return
	changed.emit(section)
	EventBus.settings_applied.emit()


## Schreibt alle Sektionen in die Einstellungsdatei.
func save() -> void:
	var err: Error = data.to_config().save(SAVE_PATH)
	if err != OK:
		push_warning("Speichern der Einstellungen fehlgeschlagen: %s" % error_string(err))


## Ton bei Fokusverlust stumm, bei Fokus wiederherstellung neu anwenden.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and data.audio.mute_unfocused:
		AudioApplier.set_focus_muted(true, data.audio.master)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioApplier.apply(data.audio)
