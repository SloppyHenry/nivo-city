class_name ActionPrompt
extends Control
## The one thing to do right here, as a larger key cap with a verb below the screen centre
## ("[F] Einsteigen"). Fades and slides in, glows softly in the violet of the menus and flashes on press.
## [member source] answers whether the action is possible now. Of several prompts for the same key
## only one shows: the one whose node gets the key first.

const SIZE := 10
const RISE := 6.0
const FADE := 0.18
const PULSE_RATE := 2.2
const FLASH := 0.25
## Below the centre, where the figure stands in the third-person view.
const BELOW_CENTRE := 42.0
## Vertical spacing (px) when multiple prompts are visible at the same time.
const ROW_STEP := 26.0

static var _active: Array[ActionPrompt] = []
## All prompts in the tree.
static var _asking: Array[ActionPrompt] = []

## Returns true while the action is possible.
var source: Callable
## Optional dynamic verb source: returns the verb string while possible, "" otherwise.
var text_source: Callable
var keys := "F"
var pad_key := "Y"
var verb := "Einsteigen"
## Input action that triggers it (for the flash).
var action := &"enter_car"

var _box: StyleBoxFlat
var _key: Label
var _verb_label: Label
## Whether the action is possible, as of the last frame.
var _wants := false
var _shown := 0.0
var _stack_y := 0.0
var _time := 0.0
var _flash := 0.0


## The one prompt style for the use key (F, pad X): [param verb_source] returns the verb
## while the action is possible, "" otherwise. Every "press F to …" in the world uses this.
static func use_key(prompt_name: String, verb_source: Callable) -> ActionPrompt:
	var out := ActionPrompt.new()
	out.name = prompt_name
	out.keys = "F"
	out.pad_key = "X"
	out.action = &"interact"
	out.text_source = verb_source
	return out


## Whether the prompt is on screen right now (faded in at least halfway).
func showing() -> bool:
	return modulate.a > 0.5


func _exit_tree() -> void:
	_active.erase(self)
	_asking.erase(self)


func _enter_tree() -> void:
	if not _asking.has(self):
		_asking.append(self)


## Does another prompt for the same key go first? Godot hands unhandled input to the last node
## of the tree first, so the node behind the prompt decides.
func outranked() -> bool:
	return _asking.any(func(p: ActionPrompt) -> bool: return p.keys == keys and p._before(self))


func _before(other: ActionPrompt) -> bool:
	if self == other or not _wants:
		return false
	var mine := _asker()
	var its := other._asker()
	return _place(mine) > _place(its)


## Indices from the root down to [param node]; larger means later in the tree.
static func _place(node: Node) -> Array[int]:
	var out: Array[int] = []
	while node != null:
		out.push_front(node.get_index(true))
		node = node.get_parent()
	return out


## The node whose method answers for this prompt; the prompt itself if it is none.
func _asker() -> Node:
	var from := text_source if text_source.is_valid() else source
	var node := from.get_object() as Node if from.is_valid() else null
	return node if node != null else self


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var line := KeyCap.entry(keys, verb, SIZE, NeonPalette.MOON)
	line.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	line.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(line)
	var cap := line.get_child(0) as PanelContainer
	_box = cap.get_theme_stylebox("panel") as StyleBoxFlat
	_key = cap.get_child(0) as Label
	_verb_label = line.get_child(line.get_child_count() - 1) as Label
	modulate.a = 0.0


func _process(delta: float) -> void:
	var want := false
	if text_source.is_valid():
		var dynamic := str(text_source.call())
		want = not dynamic.is_empty()
		if want and _verb_label.text != dynamic:
			_verb_label.text = dynamic
	else:
		want = source.is_valid() and bool(source.call())
	_wants = want
	if outranked():  # at once: two prompts for one key must not cross-fade either
		want = false
		_shown = 0.0
	_shown = move_toward(_shown, 1.0 if want else 0.0, delta / FADE)
	var slot := _slot(want or _shown > 0.01)
	var target_y := float(slot) * ROW_STEP
	_stack_y = (
		target_y if _shown <= 0.01 else move_toward(_stack_y, target_y, delta * ROW_STEP * 8.0)
	)
	_time += delta
	_flash = maxf(0.0, _flash - delta / FLASH)
	_key.text = PadMode.text(pad_key) if PadMode.active() else keys
	var ease_in := _shown * _shown * (3.0 - 2.0 * _shown)
	modulate.a = ease_in
	offset_top = BELOW_CENTRE + _stack_y + (1.0 - ease_in) * RISE
	offset_bottom = offset_top
	var pulse := 0.5 + 0.5 * sin(_time * PULSE_RATE)
	_box.shadow_color = Color(KeyCap.EDGE, 0.15 + 0.2 * pulse + 0.5 * _flash)
	_box.shadow_size = 2 + int(round(2.0 * pulse + 3.0 * _flash))
	_box.bg_color = Color(NeonMenuColors.deep.lerp(KeyCap.EDGE, 0.6 * _flash), 0.95)


func _input(event: InputEvent) -> void:
	if modulate.a > 0.5 and event.is_action_pressed(action):
		_flash = 1.0


## Keeps visible prompts ordered in a vertical stack so no two ever overlap.
func _slot(visible_now: bool) -> int:
	_active = _active.filter(func(p: ActionPrompt) -> bool: return is_instance_valid(p))
	if visible_now:
		if not _active.has(self):
			_active.append(self)
		return _active.find(self)
	_active.erase(self)
	return 0
