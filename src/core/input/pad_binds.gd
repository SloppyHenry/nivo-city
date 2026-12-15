class_name PadBinds
extends RefCounted
## Controller button layout (setting `controls.pad_buttons`, docs/concepts/CONTROLLER.md).
## The game is written for the default layout, the "logical" buttons. The player may swap the
## jobs of two buttons or give a back button (L4, L5, R4, R5) the job of another one. The map
## holds physical button -> logical button for the changed buttons only.

## Buttons that can trade jobs. LT/RT are axes and Guide belongs to Steam.
const SWAPPABLE: Array[int] = [
	JOY_BUTTON_A,
	JOY_BUTTON_B,
	JOY_BUTTON_X,
	JOY_BUTTON_Y,
	JOY_BUTTON_BACK,
	JOY_BUTTON_START,
	JOY_BUTTON_LEFT_STICK,
	JOY_BUTTON_RIGHT_STICK,
	JOY_BUTTON_LEFT_SHOULDER,
	JOY_BUTTON_RIGHT_SHOULDER,
	JOY_BUTTON_DPAD_UP,
	JOY_BUTTON_DPAD_DOWN,
	JOY_BUTTON_DPAD_LEFT,
	JOY_BUTTON_DPAD_RIGHT,
]
## Back buttons: no job of their own, they copy one.
const PADDLES: Array[int] = [
	JOY_BUTTON_PADDLE1, JOY_BUTTON_PADDLE2, JOY_BUTTON_PADDLE3, JOY_BUTTON_PADDLE4
]
## Prompt names in Xbox terms. SDL paddles: 1 right upper, 2 left upper, 3 right lower, 4 left.
const NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "↑",
	JOY_BUTTON_DPAD_DOWN: "↓",
	JOY_BUTTON_DPAD_LEFT: "←",
	JOY_BUTTON_DPAD_RIGHT: "→",
	JOY_BUTTON_PADDLE1: "R4",
	JOY_BUTTON_PADDLE2: "L4",
	JOY_BUTTON_PADDLE3: "R5",
	JOY_BUTTON_PADDLE4: "L5",
}

## The layout in use, set by [ControlsApplier].
static var current: Dictionary = {}
## Counts the changes of [member current], so views know when to redraw.
static var revision := 0


static func use(map: Dictionary) -> void:
	current = map.duplicate()
	revision += 1


## The job (logical button) of physical [param button] in [member current].
static func logical(button: int) -> int:
	return logical_in(current, button)


## The physical button doing the job of [param job]; a regular button before a back button.
static func physical(job: int) -> int:
	var all := physicals_in(current, job)
	return job if all.is_empty() else all[0]


## The Xbox prompt name of the button that does [param name]'s job now ("A" -> "Y").
static func shown_name(name: String) -> String:
	var job: Variant = NAMES.find_key(name)
	if job == null or job in PADDLES:
		return name
	return str(NAMES.get(physical(job), name))


static func logical_in(map: Dictionary, button: int) -> int:
	return int(map.get(button, button))


## All physical buttons with the job [param job], regular buttons first.
static func physicals_in(map: Dictionary, job: int) -> Array[int]:
	var out: Array[int] = []
	for button: int in SWAPPABLE + PADDLES:
		if logical_in(map, button) == job and (button in SWAPPABLE or map.has(button)):
			out.append(button)
	return out


## [param map] after physical [param target] takes the job of physical [param source].
## Two regular buttons swap their jobs; a back button copies the job, and pressing the back
## button itself clears it.
static func assign(map: Dictionary, target: int, source: int) -> Dictionary:
	var out := map.duplicate()
	if target in PADDLES:
		var job := logical_in(map, source)
		if source == target or job in PADDLES:
			out.erase(target)
		else:
			out[target] = job
		return out
	if target not in SWAPPABLE or source == target:
		return out
	if source in PADDLES:
		if not map.has(source):
			return out
		source = physical_of(map, logical_in(map, source))
	var job := logical_in(map, source)
	out[source] = logical_in(map, target)
	out[target] = job
	for button: int in SWAPPABLE:
		if out.get(button, button) == button:
			out.erase(button)
	return out


static func physical_of(map: Dictionary, job: int) -> int:
	var all := physicals_in(map, job)
	return job if all.is_empty() else all[0]


## [param raw] if it is a valid layout (regular buttons swapped among themselves, back
## buttons with a regular job), otherwise the default layout {}.
static func valid(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var map: Dictionary = raw
	var jobs := {}
	for key: Variant in map:
		var value: Variant = map[key]
		if typeof(key) != TYPE_INT or typeof(value) != TYPE_INT or value not in SWAPPABLE:
			return {}
		if key in SWAPPABLE:
			jobs[value] = true
		elif key not in PADDLES:
			return {}
	for key: int in map:
		if key in SWAPPABLE and not jobs.has(key):
			return {}
	if jobs.size() != map.keys().filter(func(k: int) -> bool: return k in SWAPPABLE).size():
		return {}
	return map.duplicate()
