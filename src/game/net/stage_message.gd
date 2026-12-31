class_name StageMessage
extends RefCounted
## Messages of the desks for light and sound at a stage ([StageDesk]).

## `aenderung`: {licht: {…}, ton: {…}} or {auto: true}; `gehoert_ms`: position in the track the
## player heard when pressing, -1 if none.
const PULT_STELLEN := "pult_stellen"
## `pulte`: {house id: {stand: {wer, stand}}}, `stand` as JSON (native/rust/src/show/console.rs).
const PULT_STAND := "pult_stand"

## Answers for one player that [signal GameClient.taxi_answered] passes on as they are.
const ANSWERS: Array[String] = [
	MobilMessage.TAXI_PREIS,
	MobilMessage.TAXI_LOS,
	MobilMessage.AUTO_ORT,
	HomeMessage.BESUCH_STAND,
	ResidentMessage.BEWOHNER_ANTWORT,
	ResidentMessage.BEWOHNER_AUFTRAG,
	NightMessage.NACHT_STAND,
	StoreMessage.LADEN_STAND,
	StoreMessage.LADEN_EREIGNIS,
	InstrumentMessage.NACHT_KLANG,
	PULT_STAND,
	ParkingMessage.PARKEN_STAND,
	ParkingMessage.PARKEN_UMGESETZT,
	WorksMessage.WERK_STAND,
	RideMessage.FAHRT_STAND,
	MetroMessage.UBAHN_STAND,
	BoatMessage.LIST,
]

const REQUESTS: Array[String] = [PULT_STELLEN]

const FIELDS: Dictionary = {
	PULT_STELLEN:
	{
		"anfrage_id": GameMessage.Kind.WHOLE,
		"spieler_id": GameMessage.Kind.TEXT,
		"haus": GameMessage.Kind.TEXT,
		"platz": GameMessage.Kind.WHOLE,
		"aenderung": GameMessage.Kind.MAP,
		"gehoert_ms": GameMessage.Kind.WHOLE,
	},
	PULT_STAND: {"spieler_id": GameMessage.Kind.TEXT, "pulte": GameMessage.Kind.MAP},
}


static func change(
	request_id: int, player_id: String, desk: Dictionary, wish: Dictionary, heard_ms: int
) -> Dictionary:
	return {
		"typ": PULT_STELLEN,
		"anfrage_id": request_id,
		"spieler_id": player_id,
		"haus": desk["haus"],
		"platz": desk["platz"],
		"aenderung": wish,
		"gehoert_ms": heard_ms,
	}


static func state(player_id: String, desks: Dictionary) -> Dictionary:
	return {"typ": PULT_STAND, "spieler_id": player_id, "pulte": desks}
