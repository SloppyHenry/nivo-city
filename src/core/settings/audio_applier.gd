class_name AudioApplier
extends RefCounted
## Wendet AudioSettings auf den AudioServer an (Busname → Feldname).
##
## Reine Hilfsklasse (statisch): Lineare 0.0 bis 1.0 werden in Dezibel umgerechnet.

const BUS_NAMES: Dictionary = {
	&"Master": "master",
	&"Music": "music",
	&"SFX": "sfx",
	&"Ambience": "ambience",
}


## Setzt die Lautstärken der vier Busse; fehlende Busse werden gemeldet.
static func apply(settings: AudioSettings) -> void:
	for bus_name: StringName in BUS_NAMES:
		var index: int = AudioServer.get_bus_index(bus_name)
		if index < 0:
			push_warning("Audio-Bus %s fehlt" % bus_name)
			continue
		var field: String = String(BUS_NAMES[bus_name])
		var volume: float = float(settings.get(field))
		AudioServer.set_bus_mute(index, volume <= 0.0)
		if volume > 0.0:
			AudioServer.set_bus_volume_db(index, linear_to_db(volume))


## Master stumm für Fokusverlust. Beim Aufheben wird nur dann entmutet, wenn die
## Master-Lautstärke größer 0 ist: ein Regler auf 0 bleibt stumm.
static func set_focus_muted(muted: bool, master_volume: float = 1.0) -> void:
	var index: int = AudioServer.get_bus_index(&"Master")
	if index >= 0:
		AudioServer.set_bus_mute(index, muted or master_volume <= 0.0)
