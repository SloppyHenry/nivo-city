class_name MessageFields
extends RefCounted
## Required fields of the message classes besides [GameMessage] and [AccountMessage].


## Fields of [param type]; {} if no class knows it.
static func of(type: String) -> Dictionary:
	for fields: Dictionary in [
		ChatMessage.FIELDS,
		TuningMessage.FIELDS,
		PetMessage.FIELDS,
		ResidentMessage.FIELDS,
		LifeMessage.FIELDS,
		MobilMessage.FIELDS,
		HomeMessage.FIELDS,
		InstrumentMessage.FIELDS,
		MusicMessage.FIELDS,
		WeatherMessage.FIELDS,
		ShopMessage.FIELDS,
		StoreMessage.FIELDS,
		NightMessage.FIELDS,
		StageMessage.FIELDS,
		ParkingMessage.FIELDS,
		WorksMessage.FIELDS,
		RideMessage.FIELDS,
		CinemaMessage.FIELDS,
		MetroMessage.FIELDS,
	]:
		if fields.has(type):
			return fields[type]
	return {}
