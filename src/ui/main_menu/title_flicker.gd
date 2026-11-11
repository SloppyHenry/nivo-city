class_name TitleFlicker
extends Label
## Neon-Flackern für den Titel: meist ruhig, gelegentlich 2-4 kurze Aussetzer.
##
## Der Tween läuft an [member self] und wird deshalb mit dem Node freigegeben.

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Farbe und Outline setzen und den ersten Flacker-Block anstoßen.
func _ready() -> void:
	_rng.randomize()
	add_theme_color_override("font_color", NeonPalette.NEON_PINK)
	add_theme_color_override("font_outline_color", NeonPalette.NEON_CYAN)
	add_theme_constant_override("outline_size", 2)
	_schedule()


## Pause, dann 2-4 kurze Aussetzer, danach neu planen.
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
