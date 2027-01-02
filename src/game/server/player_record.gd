class_name PlayerRecord
extends RefCounted
## Everything the server knows about a player: profile, money and last accepted position.

var id: String = ""
var name: String = ServerSections.DEFAULT_NAME
## Appearance: [method AvatarConfig.to_dict] or `{"seed": n}` (see [AvatarCheck]).
var avatar: Dictionary = {"seed": ServerSections.DEFAULT_AVATAR_SEED}
## Build plan of the own car ([TuningRules]); {} = factory, sent to everyone with the profile.
var car: Dictionary = {}
## The other owned cars, type -> plan; only the player gets them.
var garage: Dictionary = {}
var wallet := Wallet.new()
## Reputation, property, shift and contacts ([LifeRules]).
var leben: Dictionary = {}
## Phone settings ([LifeRules]).
var handy: Dictionary = {}
## Music player and radio ([MusicRules]); {} without the library.
var musik: Dictionary = {}
## Where the last `musik_stand` was made for ([method MusicDesk.place_of]). Not saved.
var music_place: String = ""
## Whether others see headphones on the figure ([method MusicDesk.stand]). Not saved.
var headphones_worn: bool = false
## What others hear from the stereo of the car ([method MusicRules.outside]). Not saved.
var car_music: Dictionary = {}
## Wall clock (ms) at which the running track ends, 0 = nothing due ([MusicClock]). Not saved.
var music_due_ms: int = 0
## Messages ([PhoneRules]); saved with the world, never part of the game state.
var post: Dictionary = {}
## Own pets ([PetRules]); {} without any.
var tiere: Dictionary = {}
## Relationships with residents (`beziehungen`, [RelationRules]).
var beziehungen: Dictionary = {}
## One-time text for the next login ([HomeMove]); saved until then.
var notice: String = ""
## SHA-256 of the token ([PlayerToken]); "" as long as none is issued. Never sent to clients.
var token_hash: String = ""
## true once the player has said `hallo`.
var connected: bool = false
## false as long as no position is accepted yet (new or just loaded).
var has_position: bool = false
var position := Vector2.ZERO
var yaw: float = 0.0
var mode: int = PlayerModeSwitch.Mode.FUSS
## In the water ([SwimRules]): posture and height of the feet; not saved.
var posture: int = 0
var height := NAN
## Near a ride ([RidesDesk]) the height counts on land as well; not saved.
var by_ride: bool = false
## Jumps on foot ([JumpRules]): counted ones, last reported number (-1 = none), server time.
var jumps: int = 0
var jump_number: int = -1
var jumped_at: float = -1.0
## true if a position was ever accepted or taken over from the world state.
var has_spot: bool = false
## Place indoors ([ServerPlace]); {} outdoors.
var place: Dictionary = {}
## Server time in seconds at which the position was accepted.
var seen_at: float = 0.0
## Distance budget in m and time of the last vehicle-change allowance ([MovementCheck]).
var budget: float = 0.0
var switched_at: float = 0.0
## Metres left of the paid taxi ride ([TaxiDesk]); 0 without one. Not saved.
var taxi_m: float = 0.0
## Metres driven since the last booking ([MobilDesk]).
var drive_m: float = 0.0
## Mode (-1 without a position), position and facing before the last accepted report.
var last_mode: int = -1
var last_position := Vector2.ZERO
var last_yaw := 0.0
## The route {ziel, punkte, meter}, {} without a goal; not saved.
var navi: Dictionary = {}
var navi_checked: float = -INF
var navi_routed: float = -INF
## Height the car last reported, NAN = unknown (decks above each other, [ParkingDesk]); not saved.
var drive_y := NAN
## The same, kept after getting out: the level the car stands on ([RoadLevels]); not saved.
var car_y := NAN
## Drives a borrowed car, not the own one ([OwnCarDesk]); not saved.
var borrowed_car: bool = false
## The place of the own car was looked at since the record was loaded ([OwnCarDesk]); not saved.
var car_checked: bool = false
## So many reports on foot may still follow after getting in ([OwnCarDesk]); not saved.
var boarding: int = 0
## The car taken over from the traffic {typ, farbe} while driving it, and the last one left
## standing {typ, farbe, x, z, yaw, hoehe} ([TakenCar]); not saved.
var taken_car: Dictionary = {}
var left_car: Dictionary = {}


func _init(player_id: String = "") -> void:
	id = player_id
	musik = MusicRules.sanitize({})


## Leaves the session: position unknown, cars taken over from the traffic are gone.
func sign_off() -> void:
	connected = false
	has_position = false
	jump_number = -1
	boarding = 0
	taken_car = {}
	left_car = {}


## Takes over an accepted position.
func move_to(pos: Vector2, heading: float, new_mode: int, time: float) -> void:
	last_mode = mode if has_position else -1
	if new_mode == PlayerModeSwitch.Mode.TAXI:
		taxi_m -= position.distance_to(pos)
	elif mode == PlayerModeSwitch.Mode.TAXI:
		taxi_m = 0.0  # got out: the rest of the ride is gone
	last_position = position
	last_yaw = yaw
	position = pos
	yaw = heading
	mode = new_mode
	seen_at = time
	has_position = true
	has_spot = true


## Last position as section `lage` {x, z, yaw, modus}; {} without a position.
func spot_dict() -> Dictionary:
	if not has_spot:
		return {}
	var out := {"x": position.x, "z": position.y, "yaw": yaw, "modus": mode}
	if not place.is_empty():
		out["ort"] = place.duplicate()
	return out


## Takes over a saved position (validated, see [method ServerSections.spot]).
func restore_spot(spot: Dictionary) -> void:
	if spot.is_empty():
		return
	position = Vector2(float(spot["x"]), float(spot["z"]))
	yaw = float(spot["yaw"])
	mode = int(spot["modus"])
	if mode == PlayerModeSwitch.Mode.BOOT:
		mode = PlayerModeSwitch.Mode.FUSS
	place = ServerPlace.of(spot.get("ort"))
	has_spot = true


## Sections `profil`, `geld`, `leben` and `handy` (see [ServerSections]).
func to_dict(with_post: bool = false) -> Dictionary:
	var out := {
		"profil": {"name": name, "avatar": avatar.duplicate(true), "auto": car.duplicate(true)},
		"geld": wallet.to_dict(),
	}
	if not garage.is_empty():
		out["profil"]["garage"] = garage.duplicate(true)
	if not leben.is_empty():
		out["leben"] = leben.duplicate(true)
	if not handy.is_empty():
		out["handy"] = handy.duplicate(true)
	# The game state carries the music as [method MusicDesk.with_view] shows it.
	if with_post and not musik.is_empty():
		out["musik"] = musik.duplicate(true)
	if with_post and not notice.is_empty():
		out["hinweis"] = notice
	if with_post and not post.is_empty():
		out["post"] = post.duplicate(true)
	if not tiere.is_empty():
		out["tiere"] = tiere.duplicate(true)
	if not beziehungen.is_empty():
		out["beziehungen"] = beziehungen.duplicate(true)
	return out


## Takes over validated sections; the next reported position is then accepted unchecked.
func restore(sections: Dictionary) -> void:
	var profile: Dictionary = sections["profil"]
	name = str(profile["name"])
	avatar = (profile["avatar"] as Dictionary).duplicate(true)
	car = (profile.get("auto", {}) as Dictionary).duplicate(true)
	garage = (profile.get("garage", {}) as Dictionary).duplicate(true)
	wallet.restore(sections["geld"])
	# Worlds and saves from before `leben` start with a new life.
	leben = sections["leben"] if sections.has("leben") else LifeRules.sanitize({})
	handy = sections["handy"] if sections.has("handy") else LifeRules.sanitize_phone({})
	post = sections.get("post", {})
	notice = str(sections.get("hinweis", ""))
	musik = sections["musik"] if sections.has("musik") else MusicRules.sanitize({})
	tiere = sections.get("tiere", {})
	beziehungen = sections.get("beziehungen", {})
	car_checked = false
	has_position = false
	has_spot = false
