class_name DeckTexts
extends RefCounted
## Texts of the Deck picture in the controls tab ([DeckPicture]).

## Jobs of the default buttons, short enough for the columns.
const JOBS := {
	JOY_BUTTON_A: "Springen · OK",
	JOY_BUTTON_B: "Zurück",
	JOY_BUTTON_X: "Benutzen · Handbremse",
	JOY_BUTTON_Y: "Einsteigen",
	JOY_BUTTON_BACK: "Ansicht",
	JOY_BUTTON_START: "Pause",
	JOY_BUTTON_LEFT_STICK: "Rennen · Innensicht",
	JOY_BUTTON_RIGHT_STICK: "Hupe · Abtauchen",
	JOY_BUTTON_LEFT_SHOULDER: "Radio · Reiter zurück",
	JOY_BUTTON_RIGHT_SHOULDER: "Taxi · Schicht",
	JOY_BUTTON_DPAD_UP: "Chat",
	JOY_BUTTON_DPAD_DOWN: "Karte",
	JOY_BUTTON_DPAD_LEFT: "Aufträge",
	JOY_BUTTON_DPAD_RIGHT: "Inventar",
}
const HELP := (
	"Taste wählen (Klick oder Steuerkreuz und A), dann die Taste drücken oder anklicken, "
	+ "deren Aufgabe sie bekommen soll. Zwei Tasten tauschen dabei ihre Aufgaben."
)
const IDLE := "%s: %s · A oder Klick zum Ändern"
const ASK := (
	"%s: Jetzt die Taste drücken oder anklicken, deren Aufgabe %s bekommen soll. "
	+ "Esc oder ein Klick daneben bricht ab."
)
const ASK_BACK := (
	"%s (Rückseite): Taste drücken oder anklicken, die %s nachmachen soll; %s selbst macht "
	+ "sie frei. Rücktasten sieht das Spiel nur, wenn Steam Input sie nicht selbst belegt."
)
const FIXED := "%s ist fest: Sticks und L2/R2 sind Achsen, Trackpads und Gyro stellt Steam Input ein."
