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
}
## Blade sign beside the door, across the facade so it reads along the street and does not
## cover the model's own lettering: height, distance out, past the door edge (m).
const SIGN_UP := 2.75
const SIGN_OUT := 0.7
const SIGN_SIDE := 0.5
const SIGN_PIXEL := 0.009
const SIGN_FONT := 32
const SIGN_SEEN := 60.0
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


## The neon sign of a shop.
static func shop_sign(site: Dictionary, text: String) -> Label3D:
	var out := Vector3(float(site["ox"]), 0.0, float(site["oz"]))
	var door := Vector3(float(site["px"]), float(site["y"]), float(site["pz"]))
	var label := Label3D.new()
	label.name = "Schild_" + str(site["id"]).validate_node_name()
	label.text = text
	label.font = UiFonts.title()
	label.font_size = SIGN_FONT
	label.pixel_size = SIGN_PIXEL
	label.outline_size = 6
	label.outline_modulate = Color(NeonPalette.SIGN_PANEL, 0.9)
	label.modulate = SIGN_COLORS.get(str(site["art"]), NeonPalette.WINDOW_WARM)
	label.shaded = false
	# Hundreds of shops are open: only the signs near by are drawn.
	label.visibility_range_end = SIGN_SEEN
	# On the doorstep side, away from a vending machine ([ShopMap]).
	var side := Vector3(-out.z, 0.0, out.x)
	var width := float(site.get("breite", ShopMap.DEFAULT_WIDTH))
	label.position = (
		door + out * SIGN_OUT + side * (width * 0.5 + SIGN_SIDE) + Vector3.UP * SIGN_UP
	)
	label.basis = Basis.looking_at(side, Vector3.UP)
	# Reads from both ends of the street, not mirrored from one of them.
	label.double_sided = false
	var back := label.duplicate() as Label3D
	back.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	label.add_child(back)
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
