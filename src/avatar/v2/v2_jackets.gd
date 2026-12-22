class_name V2Jackets
extends RefCounted
## Jackets that are worn closed over the top: the body model that shows them on a V2 figure,
## coloured with the jacket's colour instead of the top's.

## Jacket id -> stem of the body model (without `_m` / `_f`).
const BODIES: Dictionary = {
	"bomber": "chef",
	"leder": "chef",
	"mantel": "doctor",
	"regenmantel": "doctor",
	"weste_led": "casual3",
}


## Body stem of [param jacke]; "" if the jacket has no body of its own here.
static func body_of(jacke: String) -> String:
	return str(BODIES.get(jacke, ""))


## Palette indices for the body of [param cfg]: the jacket's colour covers the top.
static func colors_of(cfg: AvatarConfig) -> Dictionary:
	var fixed := not cfg.v2_outfit.is_empty() and V2Mapping.OUTFITS.has(cfg.v2_outfit)
	if fixed or body_of(str(cfg.parts.get("jacke", ""))).is_empty():
		return cfg.colors
	var out := cfg.colors.duplicate()
	out["oberteil"] = int(out.get("jacke", 0))
	return out
