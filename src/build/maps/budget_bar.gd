class_name BudgetBar
extends Control
## Compact budget bar in the dock: percentage of the tightest bottleneck, color by
## threshold and a tooltip with buildings, plants and lights. Measuring stays under 5 ms.

const IDLE_INTERVAL := 2.0
const SLOW_INTERVAL := 10.0
const FONT_SIZE := 6
const WIDTH := 66.0
const HEIGHT := 13.0

var percent := 0.0
var last_measure_ms := 0.0
var values: Dictionary = {}

var _fill: ColorRect
var _label: Label
var _elapsed := IDLE_INTERVAL
var _dirty := true
var _slow := false


func _ready() -> void:
	name = "BudgetBar"
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.name = "BudgetGround"
	bg.color = NeonPalette.NIGHT_SKY
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_fill = ColorRect.new()
	_fill.name = "BudgetFill"
	_fill.position = Vector2.ZERO
	_fill.size = Vector2.ZERO
	_fill.color = NeonPalette.NEON_GREEN
	add_child(_fill)
	_label = Label.new()
	_label.name = "BudgetText"
	_label.text = "Budget –"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_label.add_theme_font_override(&"font", UiFonts.mono())
	_label.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_label)


## Forces a measurement at the next opportunity (e.g. after History.changed).
func invalidate() -> void:
	_dirty = true


## Called by the build mode every frame; measures at most every 2 s or after changes.
func tick(delta: float, map: MapData, generated_count: int) -> void:
	_elapsed += delta
	var interval := 0.0 if _dirty else (SLOW_INTERVAL if _slow else IDLE_INTERVAL)
	if _elapsed < interval:
		return
	_elapsed = 0.0
	_dirty = false
	refresh(map, generated_count)


## Measures [map] and shows the result; [force] does not bypass the timing.
func refresh(map: MapData, generated_count: int) -> void:
	var t0 := Time.get_ticks_usec()
	var data := MapBudget.measure(map, generated_count)
	last_measure_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_slow = last_measure_ms >= 5.0
	values = data
	show_values(float((data.get("werte", {}) as Dictionary).get("gesamt", 0.0)), _tip(data))


## Sets the display directly (for tests and artificial load).
func show_values(pct: float, tip: String) -> void:
	percent = pct
	tooltip_text = tip
	var color := NeonPalette.NEON_GREEN
	if pct > MapBudget.ERROR_PERCENT:
		color = NeonPalette.SIGNAL_RED
	elif pct >= MapBudget.WARN_PERCENT:
		color = NeonPalette.SIGNAL_YELLOW
	_fill.color = Color(color, 0.35)
	var w := clampf(pct / 100.0, 0.0, 1.0) * size.x
	_fill.size = Vector2(w, size.y)
	_label.text = "Budget %d %%" % roundi(pct)
	_label.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT)
	queue_redraw()


func _tip(data: Dictionary) -> String:
	return (
		"Gebäude %d/%d, Pflanzen %d/%d, Lichter %d/%d\n%s"
		% [
			int(data.get("gebaeude", 0)),
			MapBudget.MAX_BUILDINGS,
			int(data.get("pflanzen", 0)),
			MapBudget.MAX_PLANTS,
			int(data.get("lichter", 0)),
			MapBudget.MAX_LAMPS,
			MapBudget.text_for(data.get("werte", {}) as Dictionary),
		]
	)
