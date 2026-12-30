class_name PadWindows
extends RefCounted
## Pad bindings of the HUD cards (docs/concepts/CONTROLLER.md, "In an open HUD window"):
## D-pad selects, A confirms, X removes, Y is the special action, B closes.

## D-pad ←↑→↓ as list entries 1–4.
const DPAD_DIGITS := {
	JOY_BUTTON_DPAD_LEFT: KEY_1,
	JOY_BUTTON_DPAD_UP: KEY_2,
	JOY_BUTTON_DPAD_RIGHT: KEY_3,
	JOY_BUTTON_DPAD_DOWN: KEY_4,
}
const INVENTORY_KEYS := {
	JOY_BUTTON_DPAD_UP: KEY_UP,
	JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
	JOY_BUTTON_Y: KEY_V,
	JOY_BUTTON_X: KEY_DELETE,
	JOY_BUTTON_A: KEY_ENTER,
	JOY_BUTTON_DPAD_LEFT: KEY_G,
	JOY_BUTTON_LEFT_SHOULDER: KEY_TAB,
	JOY_BUTTON_RIGHT_SHOULDER: KEY_TAB,
}
const INVENTORY_HINTS := {
	"[Tab]": "LB/RB", "[↑/↓]": "↑/↓", "[V]": "Y", "[Entf]": "X", "[Enter]": "A", "[G]": "←"
}
const LIST_HINTS := {"[Enter]": "A", "[⌫]": "X", "[K]": "RB"}


## Registers inventory (→), orders (←) and the counter mini-game (RB) at [param pad].
static func register(
	pad: PadHud, inventory: InventoryPanel, orders: OrderPanel, counter: CounterPanel
) -> void:
	pad.add_window(
		inventory, InventoryPanel.KEY, JOY_BUTTON_DPAD_RIGHT, INVENTORY_KEYS, INVENTORY_HINTS
	)
	pad.add_window(orders, OrderPanel.KEY, JOY_BUTTON_DPAD_LEFT, list_keys(), LIST_HINTS)
	pad.add_window(counter, CounterPanel.KEY, JOY_BUTTON_RIGHT_SHOULDER, list_keys(), LIST_HINTS)


## D-pad digits plus A = Enter, X = Backspace.
static func list_keys() -> Dictionary:
	var keys := DPAD_DIGITS.duplicate()
	keys[JOY_BUTTON_A] = KEY_ENTER
	keys[JOY_BUTTON_X] = KEY_BACKSPACE
	return keys
