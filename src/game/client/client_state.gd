class_name ClientState
extends RefCounted
## Last snapshot the server sent to the client. Display and game only read
## here; only code that takes over a server message may change it.

var player_id: String = ""
## true from the `willkommen` message on.
var welcomed: bool = false
var name: String = ""
var avatar: Dictionary = {}
## Build plan of the own car ([TuningRules]); {} = factory.
var car_plan: Dictionary = {}
## The player's other cars: type -> plan ([TuningRules]).
var garage: Dictionary = {}
## Its driving factors ([method TuningRules.values]), refreshed with every snapshot.
var car_values: Dictionary = TuningRules.FACTORY_VALUES
var cash: int = 0
var bank: int = 0
## Game seconds of the server clock.
var clock_seconds: float = 0.0
## Day rule of the server clock (`uhr.tag`, [MapEnvironment]); {} = 21:00, normal speed.
var day: Dictionary = {}
## The server's weather settings ([WeatherSettings]); the client computes the weather.
var weather: Dictionary = WeatherSettings.preset()
## Section `leben` as the server sent it ([LifeMessage]); {} until then.
var life: Dictionary = {}
## The route {ziel, punkte, meter} from `navi_route`; {} without a goal.
var navi: Dictionary = {}
## Parked city cars of the server {an, dichte} ([ParkingSetting]).
var parking: Dictionary = ParkingSetting.of(null)
## Music player as [method MusicRules.view] shows it ({} without radio); `empfangen_ms` is the
## local clock (ms) at which it arrived, for the position.
var music: Dictionary = {}
## The cinema hall the player sits in (`kino_stand`, `hall.rs`), {} outside; `empfangen_ms` is
## the local clock (ms) at which it arrived.
var cinema: Dictionary = {}
## Own pets, section `tiere` ([PetRules]); {} without any.
var pets: Dictionary = {}
## Last position {x, z, yaw, modus} from `willkommen`; {} without a saved position.
var spot: Dictionary = {}
## Own furniture storage `[{teil, farbe, anzahl}]` (`wohnung_stand` of the own apartment).
var storage: Array = []
## The server takes swimming and diving (`haltung`, `hoehe`; [SwimRules]).
var swim_net := false
## The server passes jumps on ([JumpRules]).
var jump_net := false
## The map has boats and the server hands them out ([BoatMessage]).
var boats := false
## The server passes on cars taken over from the traffic (`wagen`, [TakenCar]).
var taken_net := false
## The server takes such a car out of its traffic ([TakenTraffic]).
var numbers_net := false


## Takes over `willkommen`, `zustand`, `geld_geaendert` or `leben_geaendert`; true if something may have
## changed. Messages for other players are skipped.
func apply(msg: Dictionary) -> bool:
	if str(msg.get("spieler_id", "")) != player_id:
		return false
	match str(msg.get("typ", "")):
		GameMessage.WILLKOMMEN:
			welcomed = true
			life = {}
			spot = ServerSections.spot((msg["zustand"] as Dictionary).get("lage"))
			_apply_snapshot(msg["zustand"])
		GameMessage.ZUSTAND:
			_apply_snapshot(msg["zustand"])
		GameMessage.GELD_GEAENDERT:
			cash = int(msg["bar"])
			bank = int(msg["konto"])
		LifeMessage.LEBEN_GEAENDERT:
			life = msg["leben"]
		MobilMessage.NAVI_ROUTE:
			navi = msg["navi"] if msg["navi"].has("punkte") else {}
		MusicMessage.MUSIK_STAND:
			_take_music(msg["musik"])
		CinemaMessage.KINO_STAND:
			cinema = (msg["kino"] as Dictionary).duplicate(true)
			cinema["empfangen_ms"] = Time.get_ticks_msec()
		_:
			return false
	return true


## The electric car of [member life]; {} without one.
func car() -> Dictionary:
	for f: Variant in life.get("fahrzeuge", []):
		if f is Dictionary and str(f.get("typ", "")) == "eauto":
			return f
	return {}


## Top speed of the player's car: the reserve once the battery is empty.
func car_limit() -> float:
	var own := car()
	if own.is_empty() or int(own.get("wh", 1)) > 0:
		return CarPhysics.MAX_SPEED * float(car_values.get("hoechst", 1.0))
	return CarPhysics.RESERVE_SPEED


func _apply_snapshot(snapshot: Dictionary) -> void:
	var sections := ServerSections.sanitize(snapshot)
	name = str(sections["profil"]["name"])
	avatar = sections["profil"]["avatar"]
	car_plan = sections["profil"].get("auto", {})
	garage = sections["profil"].get("garage", {})
	car_values = TuningRules.values(car_plan)
	cash = int(sections["geld"]["bar"])
	bank = int(sections["geld"]["konto"])
	clock_seconds = float(sections["uhr"]["sekunden"])
	weather = sections["uhr"]["wetter"]
	day = sections["uhr"].get("tag", {})
	swim_net = int(snapshot.get(SwimRules.FLAG, 0)) == 1
	jump_net = int(snapshot.get(JumpRules.FLAG, 0)) == 1
	boats = int(snapshot.get(BoatMessage.FLAG, 0)) == 1
	taken_net = int(snapshot.get(TakenCar.FLAG, 0)) == 1
	numbers_net = int(snapshot.get(TakenCar.NUMBERS, 0)) == 1
	GameClock.current_day = day
	# Not from the sanitized sections: that would drop the contact names.
	if snapshot.get("leben") is Dictionary:
		life = snapshot["leben"]
	if snapshot.get("navi") is Dictionary:
		navi = snapshot["navi"] if snapshot["navi"].has("punkte") else {}
	parking = ParkingSetting.of(snapshot.get("parken"))
	if snapshot.get("musik") is Dictionary:
		_take_music(snapshot["musik"])
	pets = sections.get("tiere", {})


func _take_music(view: Dictionary) -> void:
	music = view.duplicate(true)
	music["empfangen_ms"] = Time.get_ticks_msec()
