# Controller and Steam Deck

How Nivo City plays with a gamepad and on the Steam Deck. Goal: everything the player does in the
city works without mouse and keyboard, the prompts show the buttons of the pad in the hand, and the
HUD switches to a pad layout as soon as a pad is used.

## 1. Devices

| Device | How the game sees it | What we use |
|---|---|---|
| Xbox / generic XInput pad | SDL gamepad | sticks, triggers, buttons, rumble |
| DualSense / DualShock 4 | SDL gamepad with motion sensors and touchpad | as above plus gyro, PlayStation names |
| Switch Pro / Joy-Con pair | SDL gamepad with motion sensors | as above plus gyro, Nintendo names (A/B and X/Y swapped) |
| Steam Deck, Steam Input on (default in game mode) | virtual Xbox pad plus mouse and keyboard from Steam | Xbox layout; trackpad and gyro arrive as mouse movement (Steam's "gyro to mouse") |
| Steam Deck, Steam Input off | SDL "Steam Deck" gamepad with motion sensors | gyro read directly, back buttons L4/R4/L5/R5 as paddles |

**Steam Deck detection** (`PadDevice.is_steam_deck()`): environment variable `SteamDeck=1` (set by
Steam on the Deck, also passed into Proton), DMI board `Jupiter` (LCD) or `Galileo` (OLED) from
Valve, or a connected pad whose name contains "Steam Deck". On the first start on a Deck the
controller HUD is set to "Immer" and the gyro is switched on (`PadDevice.apply_first_start`).

**Button names** (`PadGlyphs`): all pad prompts are written once in Xbox terms and translated in
one pass to the family of the pad in use (or the one chosen in the settings):

| Xbox | PlayStation | Nintendo | Steam Deck |
|---|---|---|---|
| A / B / X / Y | Kreuz / Kreis / Quadrat / Dreieck | B / A / Y / X | A / B / X / Y |
| LB / RB | L1 / R1 | L / R | L1 / R1 |
| LT / RT | L2 / R2 | ZL / ZR | L2 / R2 |
| View / Start | Create / Options | - / + | View / Start (≡) |

The UI fonts have no PlayStation symbols, so the names are written out; the D-pad uses arrows.

## 2. Layout

One rule for every context: **D-pad opens the windows, A confirms, B closes or goes back, X removes,
Y is the special action, Start pauses.**

### In the city

| Button | Bird's eye | On foot | Car |
|---|---|---|---|
| Left stick | move camera | walk | steer |
| Right stick | orbit | look around | move the camera around the vehicle; inside: look left and right |
| Gyro (if available) | – | fine look around | – |
| LT / RT | zoom | shove / punch (only outdoors) | brake/reverse / throttle |
| A | – | jump (Space on the keyboard); in the water: rise, pull up at an edge, hold when stuck: to the shore | – |
| L3 | – | run (hold) | – |
| X | – | interact | handbrake |
| Y | take car | get in | get out |
| R3 | – | dive (hold, in the water; Ctrl on the keyboard); at home: next control of the furniture in front (R) | horn |
| View | on foot | bird's eye | bird's eye |
| Start | pause menu (settings live there) | | |
| D-pad ↑ | chat (multiplayer) | | |
| D-pad ← / → / ↓ | orders (J) / inventory (I) / map (M) | | |
| RB | shift mini-game (K) | | camera distance (mouse wheel) |
| LB | – | next radio station (at home) | next radio station |

In a shop X takes and pays, B puts back, Y tries a device, the D-pad moves to the compartment
beside ([SHOPPING.md](SHOPPING.md)); at a counter card D-pad ←/→ chooses and X or ↑ orders.

### In an open HUD window (`PadHud`)

While a window is open the pad belongs to it; the city keeps the sticks.

| Window | D-pad | A | X | Y | LB / RB | B |
|---|---|---|---|---|---|---|
| Inventory | ↑/↓ select, ← give away | use | throw away | sell | previous / next tab | close |
| Orders | ←↑→↓ take offer 1–4 | hand in | give up | – | – | close |
| Counter / sweeping | ←↑→↓ item 1–4 | serve / tick off | start over | – | RB next round | close |
| Map | – | route to my car | clear goal | route to charger | RB centre on me | close |

`PadHud` turns these presses into the keys the windows already understand, marked with
`PadHud.SYNTH_DEVICE` so the prompts don't flip back to keyboard. The windows stay keyboard code.

### Steam Input template (Steam Deck)

Suggested official configuration, "Gamepad with gyro" on top of the layout above:

- Right trackpad: mouse (look around on foot, click HUD buttons), click = left mouse button.
- Gyro: as mouse, active while the right stick or right trackpad is touched.
- L4 = M (map), R4 = I (inventory), L5 = J (orders), R5 = F (interact).
- Left trackpad: scroll wheel (zoom on foot and on the map).

## 3. HUD in pad mode

Pad mode is on when the last input came from a pad (`Controller-HUD: Automatisch`), always
(`Immer`, default on the Deck, so trackpad mouse movement doesn't switch back) or never.

- The menu buttons bottom right (made for the mouse) give way to the **pad dock**: a small D-pad
  cross with the windows it opens (← orders, → inventory, ↓ map, ↑ chat) and the Start button.
- Window cards show the pad button instead of the key in the title chip and translate their key
  hints ("[Enter] abgeben" becomes "A abgeben", "1 Pommes" becomes "← Pommes").
- The key hint pill at the top shows the pad layout of the current mode in the right names.
- The navi map shows its pad help line. Left stick moves the map, the triggers zoom, L3 sets the goal at
  the cross in the middle, D-pad ↑/↓ choose a row of the legend and → hides or shows it.

## 4. Settings (tab "Steuerung", section "Controller & Steam Deck")

See `docs/tech/SETTINGS.md`: detected device, stick sensitivity, stick Y inversion, stick dead
zone, gyro on/off and sensitivity, vibration strength, button names, controller HUD.

### Button layout (heading "Belegung")

A pixel-art Steam Deck (`DeckArt`, painted once into an image by `DeckRaster` and
`DeckScreen`) with the job of every button in two lists below it (`DeckPicture`). Other pads
see the same picture with their own button names and face symbols.

- Pick a button by click or with the D-pad and A, then press or click the button whose job it
  should take. Two regular buttons swap their jobs, so no job gets lost and no button does two.
  A back button (L4, L5, R4, R5) copies a job; pressing the back button itself clears it.
- Sticks, L2/R2 (axes), trackpads and gyro are fixed here; Steam Input owns trackpads and gyro.
  The game sees the back buttons only when Steam Input does not bind them itself.
- "Tasten zurücksetzen" restores the default layout.
- The game code keeps the default ("logical") buttons. `ControlsApplier` rebinds every action
  from its default pad buttons, `PadBinds.logical` maps raw presses (`PadHud`, the pad
  keyboard, the lift panel), and `PadGlyphs` shows every prompt with the button that does the
  job now.

## 5. Later

- Item hotbar on LB/RB with a pad-selectable slot.
- Furnishing mode and world editor with the same window rule (the world editor already has
  `BuildPad`).
- HUD size setting (HUD.md rule 7); on the Deck 115 % by default.
- Steam Input action set file shipped with the Steam build.
