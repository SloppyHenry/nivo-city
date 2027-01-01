class_name StoreView
extends Node3D
## A shop in its sales room, as the server's state says ([StoreMessage]): furniture, goods,
## staff, till displays, and what every customer carries. Hangs in the room of the house, so
## all places are in the frame of the model.

const STAFF_CLIP := "bedienen_kasse-loop"
const STAFF_REST := "warten-loop"
## The staff turns to the till for so long after something happened (s).
const STAFF_BUSY_S := 6.0
const DISPLAY_FONT := 32
const DISPLAY_PIXEL := 0.0021
const FREE_TEXT := "Kasse frei"
const CLOSED_TEXT := "Geschlossen"

## "" for a furnished shop nobody runs: its shelves are full, nothing is sold.
var shop_id := ""
## Catalog entry of the kind of shop at the server's prices.
var kind: Dictionary = {}
var plan: Dictionary = {}
var wares: Dictionary = {}
var goods := StoreGoods.new()
## Player id -> what they carry ({korb, stuecke, kasse, kabine}).
var customers: Dictionary = {}
var _carries: Dictionary[String, StoreCarry] = {}
var _displays: Array[Label3D] = []
var _on_till: Array[Node3D] = []
var _staff: Array[NightFigure] = []
var _busy_until := 0.0


## The view of shop [param id] of [param p_kind] in the house [param model]; null without a
## plan.
static func create(id: String, model: String, p_kind: Dictionary) -> StoreView:
	var p_id := str(p_kind.get("id", ""))
	var p := StoreRules.plan(model, p_id)
	if p.is_empty():
		return null
	var v := StoreView.new()
	v.name = "Laden"
	v.shop_id = id
	v.plan = p
	v.price(p_kind)
	v._build(StoreRules.pieces(model, p_id))
	return v


## Takes over the catalog entry [param p_kind] (prices may change).
func price(p_kind: Dictionary) -> void:
	kind = p_kind
	for w: Dictionary in kind.get("sortiment", []):
		wares[str(w["id"])] = w


func _build(pieces: PackedFloat32Array) -> void:
	var furniture := MeshInstance3D.new()
	furniture.name = "Ladenmoebel"
	furniture.mesh = StoreFurniture.build(plan)
	furniture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(furniture)
	var body := StaticBody3D.new()
	body.name = "Ladenkollision"
	StoreFurniture.add_shapes(plan, body)
	add_child(body)
	HouseFurniture.hang(StoreRefit.pieces(plan), self, [], true)
	goods.name = "Ware"
	add_child(goods)
	goods.setup(plan, pieces, wares)
	for till: Dictionary in plan["kassen"]:
		_add_till(till)
	StoreCabin.hang_mirrors(plan, self)
	StoreLight.hang(plan, self)


func _add_till(till: Dictionary) -> void:
	var at := StoreMesh.placed(
		float(till["x"]), float(plan["boden"]), float(till["z"]), float(till["grad"])
	)
	var screens := {
		"band": Vector3(0.79, 1.23, 0.03),
		"sb": Vector3(0, 1.26, 0.12),
		"theke": Vector3(0.36, 1.36, 0.03)
	}
	var art := str(till["art"])
	var label := Label3D.new()
	label.font = UiFonts.title()
	label.font_size = DISPLAY_FONT
	label.pixel_size = DISPLAY_PIXEL
	label.outline_size = 0
	label.modulate = NeonPalette.NEON_GREEN
	label.shaded = false
	label.text = CLOSED_TEXT if shop_id.is_empty() else FREE_TEXT
	# Text reads towards +Z, the customer stands at −Z.
	var screen: Vector3 = screens.get(art, screens["theke"])
	label.transform = at * Transform3D(Basis(Vector3.UP, PI), screen)
	label.double_sided = false
	label.visible = sells()
	add_child(label)
	_displays.append(label)
	var spread := Node3D.new()
	spread.transform = (
		at * Transform3D(Basis.IDENTITY, Vector3(0, 0.88 if art == "band" else 1.0, 0))
	)
	if art == "sb":
		spread.transform = at * Transform3D(Basis.IDENTITY, Vector3(0, 0.83, 0))
	add_child(spread)
	_on_till.append(spread)
	if till["personal"] is Array and not shop_id.is_empty():
		_hire(till["personal"])


func _hire(at: Array) -> void:
	var f := NightFigure.new()
	f.position = Vector3(float(at[0]), float(plan["boden"]), float(at[1]))
	f.rotation.y = deg_to_rad(float(at[2])) + PI  # figures look towards +Z
	add_child(f)
	f.setup(hash(shop_id) + _staff.size())
	_staff.append(f)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for i: int in _staff.size():
		_staff[i].play(STAFF_CLIP if now < _busy_until else STAFF_REST, now + i * 1.7)


## Whether goods stand on shelves here; a bar serves at its counter ([ShopSpot]).
func sells() -> bool:
	return not (plan["faecher"] as Array).is_empty()


## Whether [param world] is in the sales area, or at most [param margin] m beside it; never
## where nothing is sold.
func inside(world: Vector3, margin := 0.4) -> bool:
	if shop_id.is_empty() or not sells():
		return false
	var p := to_local(world)
	if absf(p.y - float(plan["boden"])) >= 2.0:
		return false
	for r: Array in [plan["raum"]] + (plan.get("weitere", []) as Array):
		var rect := Rect2(float(r[0]), float(r[1]), 0, 0)
		rect.end = Vector2(float(r[2]), float(r[3]))
		if rect.grow(margin).has_point(Vector2(p.x, p.z)):
			return true
	return false


## Shows [param stand] of the server; [param figure] maps a player id to its [Avatar] or null.
func show_state(stand: Dictionary, figure: Callable) -> void:
	goods.show_gaps(stand.get("fehlt", []))
	customers = stand.get("kunden", {})
	for id: String in _carries.keys():
		if not customers.has(id) and _carries[id].kind != StoreCarry.BAG:
			_carries[id].queue_free()
			_carries.erase(id)
	var by_till := {}
	for id: String in customers:
		var c: Dictionary = customers[id]
		if int(c["kasse"]) >= 0:
			by_till[int(c["kasse"])] = c
		_carry_of(id, figure).show_load(str(c["korb"]), _loose(c))
	for i: int in _displays.size():
		_show_till(i, by_till.get(i, {}))


## Somebody paid or set off the alarm.
func show_event(who: String, what: String, figure: Callable) -> void:
	_busy_until = Time.get_ticks_msec() / 1000.0 + STAFF_BUSY_S
	if what == StoreMessage.PAID:
		_carry_of(who, figure).show_bag()


## The compartment [param i] of the plan.
func compartment(i: int) -> Dictionary:
	return (plan["faecher"] as Array)[i]


## Catalog entries of everything player [param id] carries, in the order it was taken.
func load_of(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for piece: Array in (customers.get(id, {}) as Dictionary).get("stuecke", []):
		out.append(wares.get(str(compartment(int(piece[0]))["ware"]), {}))
	return out


## Price of everything player [param id] carries; only what is scanned with [param scanned].
func total_of(id: String, scanned := false) -> int:
	var sum := 0
	for piece: Array in (customers.get(id, {}) as Dictionary).get("stuecke", []):
		if not scanned or bool(piece[1]):
			var w: Dictionary = wares.get(str(compartment(int(piece[0]))["ware"]), {})
			sum += int(w.get("preis", 0))
	return sum


func _carry_of(id: String, figure: Callable) -> StoreCarry:
	if not _carries.has(id):
		_carries[id] = StoreCarry.new()
		add_child(_carries[id])
	_carries[id].body = figure.call(id)
	return _carries[id]


## Meshes of what [param c] has in basket or hands: not what lies on the till, on the counter
## or on the delivery list.
func _loose(c: Dictionary) -> Array:
	if int(c["kasse"]) >= 0:
		return []
	return _meshes(c, false)


func _meshes(c: Dictionary, on_counter: bool) -> Array:
	var out := []
	for piece: Array in c["stuecke"]:
		var f := compartment(int(piece[0]))
		if str(f["art"]) == StoreGoods.SHOW or bool(f["bedient"]) and not on_counter:
			continue
		var id := str(f["ware"])
		var size: Dictionary = plan["masse"][id]
		var longest := maxf(float(size["b"]), maxf(float(size["h"]), float(size["t"])))
		if str((wares.get(id, {}) as Dictionary).get("art", "")) == "kleidung":
			longest = 0.6
		out.append([StoreShapes.mesh_of(wares.get(id, {"id": id}), size), longest])
	return out


func _show_till(i: int, c: Dictionary) -> void:
	for n: Node in _on_till[i].get_children():
		n.queue_free()
	if c.is_empty():
		_displays[i].text = FREE_TEXT
		return
	_busy_until = Time.get_ticks_msec() / 1000.0 + STAFF_BUSY_S
	var sum := 0
	var open := 0
	for piece: Array in c["stuecke"]:
		var w: Dictionary = wares.get(str(compartment(int(piece[0]))["ware"]), {})
		if bool(piece[1]):
			sum += int(w.get("preis", 0))
		else:
			open += 1
	_displays[i].text = "SUMME\n%s" % UiFormat.money(sum)
	if open > 0:
		_displays[i].text += "\nnoch %d" % open
	var pieces := _meshes(c, true)
	var wide := 1.3 if str(plan["kassen"][i]["art"]) == "band" else 0.5
	for k: int in mini(pieces.size(), 12):
		var node := MeshInstance3D.new()
		node.mesh = pieces[k][0]
		var to := minf(1.0, 0.2 / maxf(float(pieces[k][1]), 0.01))
		node.scale = Vector3.ONE * to
		var column := float(k % 6) / 5.0
		node.position = Vector3(wide * (column - 0.5) - wide * 0.25, 0, -0.12 if k < 6 else 0.1)
		_on_till[i].add_child(node)
