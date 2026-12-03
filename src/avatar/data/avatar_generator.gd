class_name AvatarGenerator
extends RefCounted
## NPC-Generator: gleicher Seed → gleicher Avatar. Zufall nur über eine eigene RandomNumberGenerator.

## Wahrscheinlichkeiten für seltene Teile.
const JACKET_CHANCE := 0.35
const ACCESSORY_CHANCE := 0.45
const AID_CHANCE := 0.12
## Anteil der Figuren, die einen ganzen Stil aus dem Blender-Stilkatalog tragen.
const STYLE_CHANCE := 0.4
const AIDS: Array[String] = [
	"gehstock", "blindenstock", "rollator", "beinprothese", "armprothese", "rollstuhl"
]

var _catalog: AvatarCatalog


func _init(catalog: AvatarCatalog) -> void:
	_catalog = catalog


func generate(seed_value: int) -> AvatarConfig:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var c := AvatarConfig.new()
	c.seed_value = seed_value
	for slot: String in AvatarCatalog.PART_SLOTS:
		var opts: Array[String] = _catalog.options(slot).filter(
			func(id: String) -> bool: return not AvatarCatalog.is_work(slot, id)
		)
		if slot == "jacke":
			c.parts[slot] = _pick(rng, opts) if rng.randf() < JACKET_CHANCE else "keine"
		else:
			c.parts[slot] = _pick(rng, opts)
	c.parts["frisur"] = _pick(rng, _catalog.options("frisur"))
	if rng.randf() < 0.3:
		var hats: Array[String] = _catalog.options("kopfbedeckung").filter(
			func(h: String) -> bool:
				return h != "keine" and not AvatarCatalog.is_work("kopfbedeckung", h)
		)
		c.parts["kopfbedeckung"] = _pick(rng, hats)
	else:
		c.parts["kopfbedeckung"] = "keine"
	c.accessories.clear()
	var normal: Array[String] = _catalog.options("accessoires").filter(
		func(a: String) -> bool:
			return not AIDS.has(a) and not AvatarCatalog.is_work("accessoires", a)
	)
	if rng.randf() < ACCESSORY_CHANCE:
		c.accessories.append(_pick(rng, normal))
	if rng.randf() < AID_CHANCE:
		c.accessories.append(_pick(rng, AIDS))
	for role: String in AvatarColors.LISTS:
		c.colors[role] = rng.randi_range(0, AvatarColors.color_count(role) - 1)
	var styles: Array[String] = AvatarStyles.names()
	if not styles.is_empty() and rng.randf() < STYLE_CHANCE:
		AvatarStyles.apply(c, _pick(rng, styles), rng.randi_range(0, 2))
	c.expression = _pick(rng, AvatarCatalog.EXPRESSIONS.slice(0, 8))
	c.height = snappedf(rng.randf_range(0.9, 1.1), 0.01)
	return c


static func _pick(rng: RandomNumberGenerator, list: Array) -> String:
	return str(list[rng.randi_range(0, list.size() - 1)])
