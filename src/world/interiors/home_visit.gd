class_name HomeVisit
extends Node
## Visits in the game ([HomeVisitDesk] decides): K at a player-apartment door in a hallway
## rings the players living in that house; someone rings at the own door → a notice,
## T opens; let into another home → T goes there; after leaving a visited home → keys 1–5
## rate it. Requests go up as [signal request_wanted] (`besuch` fields).

signal request_wanted(action: String, fields: Dictionary)

const SHOW_SECONDS := 12.0

var home: InteriorHome
## Gives the house of a player-apartment door at a point ([method InteriorGame.door_house]).
var door_house: Callable = func(_p: Vector3) -> String: return ""
var avatar_source: Callable = func() -> AvatarController: return null
var notice := Label.new()
var _ttl := 0.0
## What T does now: {"oeffnen": visitor id} or {"hingehen": {besitzer, haus}}.
var _pending: Dictionary = {}
## Owner of the visited home to rate (after leaving it).
var _rate_owner := ""
var _visiting := ""
## House of the apartment door the figure stands at ("" for none).
var _door := ""


func _ready() -> void:
	notice.visible = false
	notice.add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	notice.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	notice.add_theme_constant_override("outline_size", 4)
	notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.position.y += 70
	home.entered.connect(func(owner: String, _key: String) -> void: _visiting = owner)
	home.left.connect(_on_left)


## A `besuch_stand` from the server.
func take(msg: Dictionary) -> void:
	if str(msg.get("typ", "")) != HomeMessage.BESUCH_STAND:
		return
	var v: Dictionary = msg["besuch"]
	match str(v.get("ergebnis", "")):
		"klingelt":
			_pending = {"oeffnen": str(v["besucher"])}
			_show("%s klingelt · T: Türöffner" % v["besucher_name"])
		"herein":
			_pending = {"hingehen": v}
			_show("%s lässt dich rein · T: hingehen" % v["besitzer_name"])
		"wartet":
			_show("Es klingelt bei %s …" % v["besitzer_name"])
		"bewertet":
			_show("Danke für deine Bewertung")


func _on_left() -> void:
	if not _visiting.is_empty():
		_rate_owner = _visiting
		_pending = {}
		_show("Wie war der Besuch? 1–5: Sterne vergeben")
	_visiting = ""


func _show(text: String) -> void:
	notice.text = text
	notice.visible = true
	_ttl = SHOW_SECONDS


func _process(delta: float) -> void:
	var av: AvatarController = avatar_source.call()
	_door = door_house.call(av.position) if av != null and not home.is_inside() else ""
	if not _door.is_empty() and _ttl <= 0.0:
		notice.text = "K: klingeln"
		notice.visible = true
	elif _door.is_empty() and _ttl <= 0.0:
		notice.visible = false
	if _ttl > 0.0:
		_ttl -= delta
		if _ttl <= 0.0:
			notice.visible = false
			_pending = {}
			_rate_owner = ""


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not notice.visible:
		return
	if k.physical_keycode == KEY_K and not _door.is_empty():
		get_viewport().set_input_as_handled()
		request_wanted.emit("klingeln", {"haus": _door})
	elif k.physical_keycode == KEY_T and not _pending.is_empty():
		get_viewport().set_input_as_handled()
		_act()
	elif not _rate_owner.is_empty() and k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_5:
		get_viewport().set_input_as_handled()
		var stars := str(k.physical_keycode - KEY_0)
		request_wanted.emit("bewerten", {"besitzer": _rate_owner, "wert": stars})
		_rate_owner = ""


func _act() -> void:
	if _pending.has("oeffnen"):
		request_wanted.emit("einlassen", {"besucher": _pending["oeffnen"]})
		_show("Tür geöffnet")
	elif _pending.has("hingehen"):
		var v: Dictionary = _pending["hingehen"]
		var av: AvatarController = avatar_source.call()
		if av != null and not home.is_inside():
			home.go_home(av, {}, str(v["haus"]), str(v["besitzer"]))
		notice.visible = false
	_pending = {}
