class_name ShopWorld
extends Node3D
## Shows the shops of a [ShopMap] in the city: a warm neon sign over every shop door and a
## glowing vending machine beside the doors that have one. Display only; buying is [ShopSpot].

## Sign colour per shop kind (warm tones, see the look rules: no cold blue, no red cast).
const SIGN_COLORS: Dictionary = {
	"ramen": NeonPalette.NEON_ORANGE,
	"lebensmittel": NeonPalette.WINDOW_WARM,
	"kleidung": NeonPalette.NEON_PINK,
	"schallplatten": NeonPalette.NEON_VIOLET,
	"friseur": NeonPalette.WINDOW_MAGENTA,
	"tierbedarf": NeonPalette.NEON_GREEN,
	"tauchen": NeonPalette.NEON_YELLOW,
	"supermarkt": NeonPalette.NEON_GREEN,
	"kaufhaus": NeonPalette.NEON_PINK,
	"discounter": NeonPalette.NEON_YELLOW,
	"bioladen": NeonPalette.LEAF_SPRING_LIGHT,
	"feinkost": NeonPalette.SCHEME_GOLD_DARK,
	"wein": NeonPalette.NEON_PINK,
	"kaese": NeonPalette.NEON_YELLOW,
	"apotheke": NeonPalette.NEON_GREEN,
	"baeckerei": NeonPalette.NEON_ORANGE,
	"metzger": NeonPalette.WINDOW_MAGENTA,
	"obst": NeonPalette.LEAF_SPRING,
	"drogerie": NeonPalette.WINDOW_MAGENTA,
	"blumen": NeonPalette.NEON_PINK,
	"spielwaren": NeonPalette.NEON_ORANGE,
	"schuhe": NeonPalette.NEON_VIOLET,
	"baumarkt": NeonPalette.NEON_ORANGE,
	"elektro": NeonPalette.NEON_VIOLET,
	"kleidung_guenstig": NeonPalette.NEON_YELLOW,
	"kleidung_fein": NeonPalette.WINDOW_MAGENTA,
	"kleidung_luxus": NeonPalette.SCHEME_GOLD_DARK,
	"fisch": NeonPalette.NEON_CYAN,
	"sport": NeonPalette.NEON_GREEN,
	"optiker": NeonPalette.NEON_CYAN,
}
## Blade sign beside the door, across the facade so it reads along the street and does not
## cover the model's own lettering: height, distance out, past the door edge (m).
const SIGN_UP := 2.75
const SIGN_OUT := 0.7
const SIGN_SIDE := 0.5
const SIGN_PIXEL := 0.009
const SIGN_FONT := 32
const SIGN_SEEN := 60.0
## Panel between the two faces: depth, rim around the word, gap to the facade (m).
const SIGN_DEPTH := 0.08
const SIGN_RIM := Vector2(0.16, 0.04)
const SIGN_WALL_GAP := 0.08
## Vending machine body, glowing front and its glow.
const MACHINE := Vector3(0.9, 1.9, 0.7)
const FRONT := Vector2(0.62, 1.05)
const FRONT_GLOW := 2.4


## Builds the signs and machines of [param map]; [param kinds] from [ShopRules.catalog].
func build(map: ShopMap, kinds: Array) -> void:
	var signs := {}
	for k: Variant in kinds:
		if k is Dictionary:
			signs[str(k["id"])] = str(k.get("schild", ""))
	var body := _mat(NeonPalette.METAL_DARK, 0.7)
	var front := _mat(NeonPalette.WINDOW_WARM, 0.3, FRONT_GLOW)
	for site: Dictionary in map.sites:
		var art := str(site["art"])
		if art == ShopRules.VENDING:
			add_child(machine(site, body, front))
		elif HouseKind.is_shop(map.model_of(str(site["id"]))):
			continue  # its signs come from the map ([ShopSigns])
		elif not str(signs.get(art, "")).is_empty():
			add_child(shop_sign(site, str(signs[art])))


## The blade sign of a shop: a thin panel with the word on both faces, each the right way round.
static func shop_sign(site: Dictionary, text: String) -> Node3D:
	var out := Vector3(float(site["ox"]), 0.0, float(site["oz"]))
	var door := Vector3(float(site["px"]), float(site["y"]), float(site["pz"]))
	var root := Node3D.new()
	root.name = "Schild_" + str(site["id"]).validate_node_name()
	var word := UiFonts.title().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_FONT)
	var size := Vector3(word.x * SIGN_PIXEL, word.y * SIGN_PIXEL, SIGN_DEPTH)
	size += Vector3(SIGN_RIM.x, SIGN_RIM.y, 0.0)
	root.add_child(_panel(size))
	var color: Color = SIGN_COLORS.get(str(site["art"]), NeonPalette.WINDOW_WARM)
	for turn: float in [0.0, PI]:
		root.add_child(_word(text, color, turn))
	# On the doorstep side, away from a vending machine ([ShopMap]); long words stay clear of the wall.
	var side := Vector3(-out.z, 0.0, out.x)
	var width := float(site.get("breite", ShopMap.DEFAULT_WIDTH))
	var far := maxf(SIGN_OUT, size.x * 0.5 + SIGN_WALL_GAP)
	root.position = door + out * far + side * (width * 0.5 + SIGN_SIDE) + Vector3.UP * SIGN_UP
	root.basis = Basis.looking_at(side, Vector3.UP)
	return root


static func _panel(size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(NeonPalette.SIGN_PANEL, 0.8)
	var panel := MeshInstance3D.new()
	panel.name = "Kasten"
	panel.mesh = mesh
	panel.visibility_range_end = SIGN_SEEN
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return panel


## [param text] on the face of the panel turned by [param turn]; unseen from behind.
static func _word(text: String, color: Color, turn: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = UiFonts.title()
	label.font_size = SIGN_FONT
	label.pixel_size = SIGN_PIXEL
	label.outline_size = 6
	label.outline_modulate = Color(NeonPalette.SIGN_PANEL, 0.9)
	label.modulate = color
	label.shaded = false
	label.double_sided = false
	# Hundreds of shops are open: only the signs near by are drawn.
	label.visibility_range_end = SIGN_SEEN
	label.rotation.y = turn
	label.position = label.basis.z * (SIGN_DEPTH * 0.5 + 0.01)
	return label


## A vending machine facing out of its building.
static func machine(site: Dictionary, body: Material, front: Material) -> Node3D:
	var out := Vector3(float(site["ox"]), 0.0, float(site["oz"]))
	var root := Node3D.new()
	root.name = "Automat_" + str(site["id"]).validate_node_name()
	root.position = Vector3(float(site["px"]), float(site["y"]), float(site["pz"]))
	root.basis = Basis.looking_at(-out, Vector3.UP)
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = MACHINE
	mesh.material = body
	box.mesh = mesh
	box.position.y = MACHINE.y * 0.5
	root.add_child(box)
	var glass := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(FRONT.x, FRONT.y, 0.02)
	plate.material = front
	glass.mesh = plate
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(-0.08, MACHINE.y * 0.6, MACHINE.z * 0.5 + 0.01)
	root.add_child(glass)
	var slot := MeshInstance3D.new()
	var tray := BoxMesh.new()
	tray.size = Vector3(0.5, 0.16, 0.04)
	tray.material = _mat(NeonPalette.SIGN_PANEL, 0.9)
	slot.mesh = tray
	slot.position = Vector3(0.0, 0.32, MACHINE.z * 0.5 + 0.01)
	root.add_child(slot)
	return root


static func _mat(color: Color, rough: float, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m
