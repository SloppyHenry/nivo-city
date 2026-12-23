class_name InstrumentKeys
extends RefCounted
## Which key of the keyboard or button of the pad plays which note. Two rows of letters are two
## manuals like on every music program: the bottom rows from C3, the upper rows from C4, white
## keys in the letter rows, black ones above them. Physical places, so it fits any layout.

const LOWER_C := 48
const UPPER_C := 60
const LOWER: Array[Key] = [
	KEY_Z,
	KEY_S,
	KEY_X,
	KEY_D,
	KEY_C,
	KEY_V,
	KEY_G,
	KEY_B,
	KEY_H,
	KEY_N,
	KEY_J,
	KEY_M,
	KEY_COMMA,
	KEY_L,
	KEY_PERIOD,
	KEY_SEMICOLON,
	KEY_SLASH,
]
const UPPER: Array[Key] = [
	KEY_Q,
	KEY_2,
	KEY_W,
	KEY_3,
	KEY_E,
	KEY_R,
	KEY_5,
	KEY_T,
	KEY_6,
	KEY_Y,
	KEY_7,
	KEY_U,
	KEY_I,
	KEY_9,
	KEY_O,
	KEY_0,
	KEY_P,
	KEY_BRACKETLEFT,
	KEY_EQUAL,
	KEY_BRACKETRIGHT,
]
## Pad: the scale of C major round the cross and the buttons.
const PAD: Dictionary[JoyButton, int] = {
	JOY_BUTTON_DPAD_LEFT: 0,
	JOY_BUTTON_DPAD_DOWN: 2,
	JOY_BUTTON_DPAD_RIGHT: 4,
	JOY_BUTTON_DPAD_UP: 5,
	JOY_BUTTON_X: 7,
	JOY_BUTTON_A: 9,
	JOY_BUTTON_Y: 11,
}
const PAD_SHARP := JOY_BUTTON_RIGHT_SHOULDER
const PAD_OCTAVE := JOY_BUTTON_LEFT_SHOULDER
## White keys of an octave, for triads in the scale.
const SCALE: Array[int] = [0, 2, 4, 5, 7, 9, 11]
const BLACK: Array[int] = [1, 3, 6, 8, 10]


## Note of the physical key [param code], -1 for none.
static func note_of(code: Key) -> int:
	var i := UPPER.find(code)
	if i >= 0:
		return UPPER_C + i
	i = LOWER.find(code)
	return LOWER_C + i if i >= 0 else -1


## Letter printed on the key that plays [param note], "" for none.
static func letter(note: int) -> String:
	var code := KEY_NONE
	if note >= UPPER_C and note < UPPER_C + UPPER.size():
		code = UPPER[note - UPPER_C]
	elif note >= LOWER_C and note < LOWER_C + LOWER.size():
		code = LOWER[note - LOWER_C]
	if code == KEY_NONE:
		return ""
	var there := DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(there if there != KEY_NONE else code).left(2)


static func is_black(note: int) -> bool:
	return BLACK.has(posmod(note, 12))


## The keys of a pad button: one, or with [param chord] the triad on it in the scale, with
## [param bass] its root two octaves lower as well.
static func pad_notes(step: int, shift: int, chord: bool, bass: bool) -> PackedInt32Array:
	var root := UPPER_C + step + shift
	var out := PackedInt32Array([root])
	if chord:
		var i := SCALE.find(step)
		for k: int in [2, 4]:
			var at := i + k
			out.append(UPPER_C + shift + SCALE[at % 7] + 12 * (at / 7))
	if bass:
		out.append(root - 24)
	return out
