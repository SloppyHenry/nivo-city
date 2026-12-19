class_name FlatHome
extends Node
## Furnishing of an own bought apartment in the game ([InteriorFlats]): walking in asks the
## server for its furnishing (`adresse`, the model with the plan's least size), the pieces
## stand in an offset node at the room centre (the plan's frame has the door at z = 0), and
## F opens the furnishing editor there. The server's rules know the same plan
## (`wohnung_raum.rs`), inner walls included.

signal fetch_wanted(address: String, typ: String)

## Floor top of the plan (SLAB) minus the pieces' floor height (BODEN_Y).
const RAISE := 0.2
## Outer wall thickness of the plan (`grundriss::T`).
const WALL := 0.2
const HINT := "F: Wohnung einrichten"

var flats: InteriorFlats
var editor: HomeEditor
var hud: CanvasLayer
var avatar_source: Callable = func() -> AvatarController: return null
var cash_source: Callable = func() -> int: return 0
## The own pets (`state.pets.liste`); those at home live in the furnished flat.
var pets_source: Callable = func() -> Array: return []
var furnishing := HomeFurnishing.new()
var address := ""
var typ := ""
var editing := false
var hint := Label.new()
var _frame: Node3D


func _ready() -> void:
	hint.visible = false
	hint.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	hint.add_theme_constant_override("outline_size", 4)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position.y -= 140
	editor.closed.connect(func() -> void: editing = false)


## [InteriorFlats] walked into [param addr] ("" = out).
func on_flat(addr: String, plan_min: Vector2) -> void:
	if editing:
		editor.close()
	furnishing.clear()
	_frame = null
	address = ""
	typ = ""
	if addr.is_empty():
		return
	var info := flats.info_of(addr)
	if (
		str(info.get("wer", "")) != FlatInfo.MINE
		or not str(info.get("stand", "")) in ["selbst", "leer"]
	):
		return
	address = addr
	typ = model_of(addr, plan_min)
	fetch_wanted.emit(address, typ)


## Room model of [param addr] with the plan's least size, as the rules read it.
static func model_of(addr: String, plan_min: Vector2) -> String:
	return "wohnung:%s~%.1fx%.1f" % [addr, plan_min.x, plan_min.y]


## A `wohnung_stand` for a bought apartment.
func take(msg: Dictionary) -> void:
	if str(msg.get("typ", "")) != HomeMessage.WOHNUNG_STAND or address.is_empty():
		return
	if str(msg.get("adresse", "")) != address:
		return
	var room := flats.room()
	if room == null:
		return
	_ensure_frame(room)
	furnishing.apply(room, msg["stand"], _frame)
	_show_pets(msg["stand"])
	if editing:
		editor.update_state(msg["stand"], int(cash_source.call()))


## The pets at home sit on free spots of the furnished room, clear of furniture and walls
## (the spots come from the rules, `einrichtung_haustier.rs`).
func _show_pets(stand: Dictionary) -> void:
	var living: Array = []
	for raw: Variant in pets_source.call():
		var pet := raw as Dictionary
		var kind := PetRules.kind(str(pet.get("art", "")))
		if str(pet.get("ort", "")) == "daheim" and bool(kind.get("wohnung", true)):
			living.append(pet)
	if living.is_empty() or _frame == null:
		return
	var spots := HomeRules.pet_spots(stand, living.size())
	for i: int in mini(living.size(), spots.size()):
		var pet: Dictionary = living[i]
		var furs: Array = PetRules.kind(str(pet["art"])).get("felle", [])
		var fur := int(pet.get("fell", 0))
		var body := PetBody.new()
		body.name = "Tier_%s" % str(pet["id"])
		_frame.add_child(body)
		body.setup(
			str(pet["art"]),
			str(furs[fur]) if fur < furs.size() else "",
			false,
			str(PetRules.kind(str(pet["art"])).get("laut", ""))
		)
		var at: Vector3 = _frame.global_position + Vector3(spots[i][0], 0.0, spots[i][1])
		body.show_at(Vector2(at.x, at.z), at.y, PetBody.Act.SIT, 0.0)
		body.face(PI * 0.5 * float(i))


func _ensure_frame(room: InteriorRoom) -> void:
	if _frame != null and is_instance_valid(_frame):
		return
	_frame = Node3D.new()
	_frame.name = "EinrichtungsRahmen"
	_frame.position = Vector3(_size(room).x * 0.5, RAISE, _size(room).z * 0.5)
	room.add_child(_frame)


static func _size(room: InteriorRoom) -> Vector3:
	var m := room.model as InteriorFlatModel
	return m.plan.get("size", Vector3(6, 3, 6)) if m != null else Vector3(6, 3, 6)


func _process(_delta: float) -> void:
	var av: AvatarController = avatar_source.call()
	hint.visible = (
		not address.is_empty()
		and _frame != null
		and not editing
		and av != null
		and not flats.at_exit(av.position)
	)
	if hint.visible and str(hint.get_meta("text", "")) != HINT:
		hint.set_meta("text", HINT)
		InputHint.attach(hint, HINT, "X: Wohnung einrichten")


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not hint.visible or k == null or not k.pressed or k.echo or k.physical_keycode != KEY_F:
		return
	get_viewport().set_input_as_handled()
	open_editor()


func open_editor() -> void:
	var room := flats.room()
	if room == null or _frame == null:
		return
	var size := _size(room)
	var inner := Vector2(size.x - 2.0 * WALL, size.z - 2.0 * WALL)
	editor.set_meta(&"rahmen", {"frame": _frame, "size": inner, "hoehe": size.y})
	editing = true
	editor.open(room, avatar_source.call(), hud, furnishing.state(), int(cash_source.call()))
	editor.remove_meta(&"rahmen")
