class_name CitizenProfileGenerator
extends RefCounted
## Würfelt vielfältige [CitizenProfile] für die Bürger:innen der Stadt.
##
## Alle Würfe laufen über den übergebenen Generator; gleicher Seed ergibt
## dieselben Personen. Die Präsentation steuert nur die Gewichte der Kleidung.

## Größenband der Personen.
const HEIGHT := Vector2(0.78, 1.15)

## Band der Oberkörperbreite.
const BUILD := Vector2(0.9, 1.2)

## Laufgeschwindigkeiten in m/s.
const SPEED := Vector2(1.1, 1.7)

## Wahrscheinlichkeit für eine Neon-Haarfarbe.
const NEON_HAIR_CHANCE: float = 0.2

## Anzahl der natürlichen Haarfarben vor den Neonfarben.
const NATURAL_HAIR_COUNT: int = 5

## Wahrscheinlichkeit für eine Jacke.
const JACKET_CHANCE: float = 0.35

## Wahrscheinlichkeit für ein Hündchen.
const DOG_CHANCE: float = 0.25

## Größenband des Hündchens.
const DOG_SIZE := Vector2(0.6, 1.1)

## Gewichte für NONE, PHONE, HEADPHONES, UMBRELLA.
const ACCESSORY_WEIGHTS: Array[float] = [0.55, 0.2, 0.15, 0.1]

## Anzahl der Presentationen.
const PRESENTATION_COUNT: int = 3

## Ohrenformen des Hündchens.
const EARS_COUNT: int = 2

## Frisur-Gewichte je Presentation (FEMININE, MASCULINE, ANDROGYNOUS).
const HAIR_WEIGHTS: Array = [
	[0.2, 0.35, 0.2, 0.05, 0.05, 0.15],
	[0.4, 0.1, 0.05, 0.1, 0.15, 0.2],
	[0.25, 0.2, 0.15, 0.15, 0.1, 0.15],
]

## Kleidungs-Gewichte für PANTS, SKIRT, DRESS je Presentation.
const BOTTOM_WEIGHTS: Array = [
	[0.45, 0.3, 0.25],
	[0.8, 0.1, 0.1],
	[0.6, 0.2, 0.2],
]


## Würfelt ein komplettes Profil mit allen Merkmalen.
static func generate(rng: RandomNumberGenerator) -> CitizenProfile:
	var profile := CitizenProfile.new()
	profile.presentation = rng.randi_range(0, PRESENTATION_COUNT - 1)
	profile.height_scale = rng.randf_range(HEIGHT.x, HEIGHT.y)
	profile.build = rng.randf_range(BUILD.x, BUILD.y)
	profile.skin_tone = _pick(NeonPalette.SKIN_TONES, rng)
	_pick_hair(profile, rng)
	_pick_clothing(profile, rng)
	_pick_accessory(profile, rng)
	_pick_dog(profile, rng)
	profile.walk_speed = rng.randf_range(SPEED.x, SPEED.y)
	return profile


## Frisur und Haarfarbe; Neonfarben kommen getrennt vom natürlichen Band.
static func _pick_hair(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	var styles: Array[float] = []
	styles.assign(HAIR_WEIGHTS[profile.presentation])
	profile.hair_style = pick_weighted(styles, rng)
	var top: int = NATURAL_HAIR_COUNT - 1
	var low: int = 0
	if rng.randf() < NEON_HAIR_CHANCE:
		low = NATURAL_HAIR_COUNT
		top = NeonPalette.HAIR_COLORS.size() - 1
	profile.hair_color = _pick_range(NeonPalette.HAIR_COLORS, low, top, rng)


## Untere Kleidung nach Präsentation und die drei Kleidfarben.
static func _pick_clothing(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	var bottoms: Array[float] = []
	bottoms.assign(BOTTOM_WEIGHTS[profile.presentation])
	profile.bottom = pick_weighted(bottoms, rng)
	profile.top_color = _pick(NeonPalette.CLOTHING, rng)
	profile.bottom_color = _pick(NeonPalette.CLOTHING, rng)
	profile.has_jacket = rng.randf() < JACKET_CHANCE
	if profile.has_jacket:
		profile.jacket_color = _pick(NeonPalette.CLOTHING, rng)


## Accessoire nach der festen Gewichtsliste.
static func _pick_accessory(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	profile.accessory = pick_weighted(ACCESSORY_WEIGHTS, rng)


## Führt ein Hündchen mit oder lässt es weg.
static func _pick_dog(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	profile.has_dog = rng.randf() < DOG_CHANCE
	if not profile.has_dog:
		return
	profile.dog_size = rng.randf_range(DOG_SIZE.x, DOG_SIZE.y)
	profile.dog_fur = _pick(NeonPalette.DOG_FUR, rng)
	profile.dog_ears = rng.randi_range(0, EARS_COUNT - 1)


## Wählt einen Eintrag aus einer Liste innerhalb eines Indexbands.
static func _pick_range(
	list: Array[Color], low: int, high: int, rng: RandomNumberGenerator
) -> Color:
	return list[rng.randi_range(low, high)]


## Wählt einen Eintrag aus einer ganzen Liste.
static func _pick(list: Array[Color], rng: RandomNumberGenerator) -> Color:
	return _pick_range(list, 0, list.size() - 1, rng)


## Liefert den Index eines Gewichts; bei leerer Liste oder Überlauf den letzten.
static func pick_weighted(weights: Array[float], rng: RandomNumberGenerator) -> int:
	if weights.is_empty():
		return 0
	var sum: float = 0.0
	for weight: float in weights:
		sum += weight
	var drawn: float = rng.randf() * sum
	var index: int = 0
	for weight: float in weights:
		if drawn < weight:
			return index
		drawn -= weight
		index += 1
	return weights.size() - 1


## Würfelt count Profile in derselben Reihenfolge.
static func generate_many(
	count: int, rng: RandomNumberGenerator
) -> Array[CitizenProfile]:
	var result: Array[CitizenProfile] = []
	for _i: int in count:
		result.append(generate(rng))
	return result
