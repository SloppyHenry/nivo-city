class_name TitleFlicker
extends Label
## Neon flicker for the title: mostly calm, occasionally 2-4 short dropouts.
##
## The tween runs on [member self] and is therefore freed with the node.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Sets color and outline and kicks off the first flicker block.
func _ready() -> void:
	_rng.randomize()
	add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	add_theme_color_override("font_outline_color", NeonPalette.NEON_CYAN)
	add_theme_constant_override("outline_size", 2)
	_schedule()


## Pause, then 2-4 short dropouts, then reschedule.
func _schedule() -> void:
	var tween: Tween = create_tween()
	tween.tween_interval(_rng.randf_range(2.0, 6.0))
	var count: int = _rng.randi_range(2, 4)
	for _i: int in count:
		tween.tween_property(self, "modulate:a", 0.25, 0.01)
		tween.tween_interval(_rng.randf_range(0.04, 0.1))
		tween.tween_property(self, "modulate:a", 1.0, 0.01)
		tween.tween_interval(_rng.randf_range(0.04, 0.12))
	tween.finished.connect(_schedule)
