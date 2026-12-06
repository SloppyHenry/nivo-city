class_name AvatarProfile
extends RefCounted
## From the stored profile to the [AvatarConfig]: the full form or `{"seed": n}`.


## The figure for [param raw]; anything unusable gives the default figure.
static func config(raw: Dictionary) -> AvatarConfig:
	var data := AvatarCheck.clean(raw)
	if data.has("teile"):
		return AvatarConfig.from_dict(data)
	return generate(int(data.get("seed", ServerSections.DEFAULT_AVATAR_SEED)))


## The figure from the generator; same seed, same figure.
static func generate(seed_value: int) -> AvatarConfig:
	return AvatarGenerator.new(AvatarCheck.catalog()).generate(seed_value)


## Short form for a player without an own profile: derived from the ID so everyone sees the same figure.
static func fallback(player_id: String) -> Dictionary:
	return {"seed": player_id.hash()}
