class_name AvatarProfile
extends RefCounted
## Vom gespeicherten Profil zur [AvatarConfig]: die volle Form oder `{"seed": n}`.


## Die Figur zu [param raw]; Unbrauchbares ergibt die Standardfigur.
static func config(raw: Dictionary) -> AvatarConfig:
	var data := AvatarCheck.clean(raw)
	if data.has("teile"):
		return AvatarConfig.from_dict(data)
	return generate(int(data.get("seed", ServerSections.DEFAULT_AVATAR_SEED)))


## Die Figur aus dem Generator; gleicher Startwert, gleiche Figur.
static func generate(seed_value: int) -> AvatarConfig:
	return AvatarGenerator.new(AvatarCheck.catalog()).generate(seed_value)


## Kurzform für einen Spieler ohne eigenes Profil: aus der ID, damit alle dieselbe Figur sehen.
static func fallback(player_id: String) -> Dictionary:
	return {"seed": player_id.hash()}
