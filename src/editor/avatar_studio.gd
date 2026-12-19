@tool
class_name AvatarStudio
extends Node3D
## Editor showroom for inspecting and tweaking [AvatarConfig] resources live
## on the real [V2Rig] 3D character.

const DEFAULT_CFG: AvatarConfig = preload("res://resources/config/avatar_preview_default.tres")
const RIG_NAME := "_PreviewRig"

@export var avatar_config: AvatarConfig = DEFAULT_CFG:
	set(v):
		avatar_config = v
		if is_inside_tree():
			rebuild()

@export var headphones: bool = false:
	set(v):
		headphones = v
		if is_inside_tree():
			rebuild()

@export var seed_override: int = 0:
	set(v):
		seed_override = v
		if is_inside_tree() and seed_override > 0:
			_apply_seed(seed_override)


func _ready() -> void:
	rebuild.call_deferred()


## Rebuilds the 3D [V2Rig] from [member avatar_config].
func rebuild() -> void:
	var old := get_node_or_null(RIG_NAME)
	if old != null:
		remove_child(old)
		old.queue_free()
	var cfg := avatar_config if avatar_config != null else DEFAULT_CFG
	if cfg == null:
		return
	var shown := AvatarConfig.from_dict(cfg.to_dict())
	if headphones:
		shown.parts["kopfbedeckung"] = "kopfhoerer"
	var rig := V2Rig.new()
	rig.name = RIG_NAME
	add_child(rig)
	rig.apply(shown)
	var lbl := get_node_or_null("InfoLabel") as Label3D
	if lbl != null:
		lbl.text = (
			"Kopf: %s · Outfit: %s · %.2f m"
			% [
				str(shown.parts.get("kopf", "crt")),
				(
					shown.v2_outfit
					if not shown.v2_outfit.is_empty()
					else str(shown.parts.get("oberteil", ""))
				),
				shown.height,
			]
		)


## Generates a random avatar from [param seed_val] and shows it immediately.
func _apply_seed(seed_val: int) -> void:
	var gen := AvatarGenerator.new(AvatarCatalog.new())
	avatar_config = gen.generate(seed_val)
