class_name PadControls
extends RefCounted
## What the gamepad does with one control of an editor bar ([BuildDockPad]): buttons and
## check boxes are pressed, dropdowns open or step through their entries, sliders and number
## fields change their value. Works on any bar without the bar knowing about the pad.

## Sliders change by this share of their range per press (at least one step).
const SLIDER_SHARE := 0.05


## True for a visible, usable control the pad can stand on.
static func usable(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	if c is BaseButton:
		return not (c as BaseButton).disabled
	if c is Slider or c is SpinBox:
		return (c as Range).editable if c is SpinBox else (c as Slider).editable
	return false


## Gives [param c] the GUI focus (bars show the focused name); a number field keeps none,
## its text line would take the D-pad.
static func focus(c: Control) -> void:
	if c is SpinBox:
		var owner := c.get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()
		return
	c.focus_mode = Control.FOCUS_ALL
	c.grab_focus()


## ↑/↓ on [param c]: [param delta] +1 up, −1 down. True if [param c] has a value to change.
static func change(c: Control, delta: int) -> bool:
	if c is OptionButton:
		var o := c as OptionButton
		if o.item_count == 0:
			return true
		var i := clampi(o.selected + -delta, 0, o.item_count - 1)
		if i != o.selected:
			o.select(i)
			o.item_selected.emit(i)
		return true
	var stepper := ToolStepper.of(c)
	if stepper != null:
		stepper.nudge(delta)
		return true
	if c is Slider or c is SpinBox:
		var r := c as Range
		var step := r.step if r.step > 0.0 else 1.0
		if c is Slider:
			step = maxf(step, snappedf((r.max_value - r.min_value) * SLIDER_SHARE, step))
		r.value += step * delta
		return true
	return false


## A on [param c]: opens a dropdown, toggles a check box, presses a button.
static func activate(c: Control) -> void:
	if c is OptionButton:
		(c as OptionButton).show_popup()
		return
	var b := c as BaseButton
	if b == null:
		return
	if b.toggle_mode:
		b.button_pressed = true if b.button_group != null else not b.button_pressed
	b.pressed.emit()


## Nearest control in the next row above ([param dir] −1) or below (+1); [param cur] if none.
static func row_neighbour(list: Array[Control], cur: Control, dir: int) -> Control:
	var from := cur.get_global_rect()
	var best := cur
	var best_score := INF
	for c: Control in list:
		var r := c.get_global_rect()
		var dy := (r.get_center().y - from.get_center().y) * dir
		if dy <= from.size.y * 0.5:
			continue
		var score := dy * 4.0 + absf(r.get_center().x - from.get_center().x)
		if score < best_score:
			best_score = score
			best = c
	return best
