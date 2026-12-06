class_name CitizenProfileGenerator
extends RefCounted
## Rolls varied [CitizenProfile]s for the city's citizens.
##
## All rolls go through the given generator; the same seed gives
## the same people. The presentation only controls the clothing weights.

## Size range of the people.
const HEIGHT := Vector2(0.78, 1.15)

## Range of the upper body width.
const BUILD := Vector2(0.9, 1.2)

## Laufgeschwindigkeiten in m/s.
const SPEED := Vector2(1.1, 1.7)

## Probability of a neon hair color.
const NEON_HAIR_CHANCE: float = 0.2

## Number of natural hair colors before the neon colors.
const NATURAL_HAIR_COUNT: int = 5

## Probability of a jacket.
const JACKET_CHANCE: float = 0.35

## Probability of a little dog.
const DOG_CHANCE: float = 0.25

## Size range of the little dog.
const DOG_SIZE := Vector2(0.6, 1.1)

## Weights for NONE, PHONE, HEADPHONES, UMBRELLA.
const ACCESSORY_WEIGHTS: Array[float] = [0.55, 0.2, 0.15, 0.1]

## Number of presentations.
const PRESENTATION_COUNT: int = 3

## Ear shapes of the little dog.
const EARS_COUNT: int = 2

## Frisur-Gewichte je Presentation (FEMININE, MASCULINE, ANDROGYNOUS).
const HAIR_WEIGHTS: Array = [
	[0.2, 0.35, 0.2, 0.05, 0.05, 0.15],
	[0.4, 0.1, 0.05, 0.1, 0.15, 0.2],
	[0.25, 0.2, 0.15, 0.15, 0.1, 0.15],
]

## Clothing weights for PANTS, SKIRT, DRESS per presentation.
const BOTTOM_WEIGHTS: Array = [
	[0.45, 0.3, 0.25],
	[0.8, 0.1, 0.1],
	[0.6, 0.2, 0.2],
]


## Rolls a complete profile with all features.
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


## Hairstyle and hair color; neon colors come separately from the natural range.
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


## Lower clothing by presentation and the three clothing colors.
static func _pick_clothing(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	var bottoms: Array[float] = []
	bottoms.assign(BOTTOM_WEIGHTS[profile.presentation])
	profile.bottom = pick_weighted(bottoms, rng)
	profile.top_color = _pick(NeonPalette.CLOTHING, rng)
	profile.bottom_color = _pick(NeonPalette.CLOTHING, rng)
	profile.has_jacket = rng.randf() < JACKET_CHANCE
	if profile.has_jacket:
		profile.jacket_color = _pick(NeonPalette.CLOTHING, rng)


## Accessory according to the fixed weight list.
static func _pick_accessory(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	profile.accessory = pick_weighted(ACCESSORY_WEIGHTS, rng)


## Brings a little dog along or leaves it out.
static func _pick_dog(profile: CitizenProfile, rng: RandomNumberGenerator) -> void:
	profile.has_dog = rng.randf() < DOG_CHANCE
	if not profile.has_dog:
		return
	profile.dog_size = rng.randf_range(DOG_SIZE.x, DOG_SIZE.y)
	profile.dog_fur = _pick(NeonPalette.DOG_FUR, rng)
	profile.dog_ears = rng.randi_range(0, EARS_COUNT - 1)


## Picks an entry from a list within an index range.
static func _pick_range(
	list: Array[Color], low: int, high: int, rng: RandomNumberGenerator
) -> Color:
	return list[rng.randi_range(low, high)]


## Picks an entry from a whole list.
static func _pick(list: Array[Color], rng: RandomNumberGenerator) -> Color:
	return _pick_range(list, 0, list.size() - 1, rng)


## Returns the index of a weight; the last one for an empty list or overflow.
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


## Rolls count profiles in the same order.
static func generate_many(count: int, rng: RandomNumberGenerator) -> Array[CitizenProfile]:
	var result: Array[CitizenProfile] = []
	for _i: int in count:
		result.append(generate(rng))
	return result
