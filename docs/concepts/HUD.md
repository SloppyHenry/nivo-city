# HUD concept

Mockups (open in a browser; the buttons at the top switch variant and situation):

- **Neon** [`mockup/hud/index.html`](../../mockup/hud/index.html): framed neon panels, bars, minimap.
- **Gedämpft** (muted) [`mockup/hud/gedaempft.html`](../../mockup/hud/gedaempft.html): the Neon layout, but every
  frame in one calm colour, no glow, colour only where it means something (money, danger).
- **Schlicht** (plain) [`mockup/hud/schlicht.html`](../../mockup/hud/schlicht.html): no frames or bars, outlined
  text only, colour as a small accent, compass instead of minimap, heat dots only during a chase.

All three are kept. The player picks one under Settings → Interface → "HUD style"; all variants read the
same `ClientState` and differ only in how they draw it.

In the game (`src/ui/hud/`): `HudView` reads `display.hud_style` (default Gedämpft) and swaps its
body when the setting changes; `HudInfo` turns the snapshot into display values; `HudFramed` draws
all three styles in one layout (colours and panels from `HudLook`; Schlicht draws no panels and
outlines the text). Layout since 2026-12 (reference screenshot): profile card top left (avatar,
name, "Ansehen · Street", bar) with cash and bank chips beside it; top right clock with game date,
place with coordinates and, only while one is running, the "Aktive Mission" card (order, shift with
time and bar) and the route, all in one width (`HudRightColumn`). New offers only blink a lamp at the
orders button (`OfferLamp`) until the menu is opened; the battery shows in the own e-car only; minimap
bottom left as a round map (`MinimapFrame`) with "N" on the rim and +/− zoom, chat above it; hotbar with the first 8
item stacks bottom centre; menu buttons bottom right (J orders, I inventory, O settings, ESC).
The I/J/K cards (`HudCard`) and the big map use the same glass panels; the key hint is a glass
pill top centre that fades out after 6 s (`HudHint`). The furnishing mode reads clock and date
from the HUD (`HudView.current_info`), so both show the same game time. Everything else in the table below follows with its system. Base resolution 640×360 like the rest of the UI, every size below is
in UI pixels.

One look for every screen (HUD, windows, menus, editors, workshop):

- **Icons**: one drawing, `assets/textures/ui/icons.svg`, shown by `UiIcon` (or `UiIcon.texture` for
  the `icon` of a button). Round lines of one width on a 24 grid. No text symbols, no second set.
- **Corners**: three radii in `NeonMenuStyle`: `RADIUS_WINDOW` (windows, HUD cards), `RADIUS`
  (buttons, tiles, fields), `RADIUS_SMALL` (bars, key caps).
- **Glass**: `NeonMenuStyle.glass_panel` / `HudParts.glass`; list cards `HoloFrame.tile_card` with a
  thin rim in the category colour.
- **Window head**: icon in the heading colour, title bright in sentence case, `close_button` right.

## 1. What the HUD has to show

Sources: [GAME_CONCEPT.md](GAME_CONCEPT.md), [PHASE0_SYSTEMS.md](PHASE0_SYSTEMS.md),
[INVENTORY_JOBS.md](INVENTORY_JOBS.md), [PHASE3_MARKT.md](PHASE3_MARKT.md), NivOS phases 4–8 and
the code in `src/ui/hud/`.

| Element | Status | Today | Planned in the new HUD |
|---|---|---|---|
| Clock (game time) | built | `HudView` | clock chip top right |
| Cash (CR) | built | `HudView` | wallet chip, rolling number, "+12 CR" floats up |
| Bank, dirty money | planned | – | second line in the wallet chip, only when not 0 |
| Standing, street cred | built | `HudView` | two small bars in the profile block |
| Running shift + remaining time | built | `HudView` | shift bar top centre with progress |
| Inventory (I) | built | `InventoryPanel` text card | unified window with tabs |
| Orders from contacts (J) | built | `OrderPanel` text card | objective tracker right + window |
| Counter mini-game (K) | built | `CounterPanel` text card | mini-game card centre right with timer and slots |
| Chat (T) | built | `ChatPanel` bottom left | stays, gets name colours and a frame while typing |
| Hosting code bar | built | `FernBar` | small network badge, details on hover / pause menu |
| FPS | built | `FpsOverlay` | unchanged (debug, settings) |
| Speedometer, indicators | built (car) | in the car model | vehicle cluster bottom right |
| Battery / fuel | built (own e-car) | `HudFramed` | chip above the menu buttons, later a ring in the vehicle cluster |
| Navigation / minimap | built | `Minimap`, `NaviMap` (M) | round minimap bottom left, big map over the whole screen, route in pink; see "City map" below |
| Heat 0–5 sirens | planned | – | row of sirens under the wallet, blinks during a chase |
| Needs: hunger, energy, mood | planned | – | three mini icons in the profile block, only loud when low |
| Life path title | planned | – | under the name in the profile block |
| Next goal ("340 CR to the moped") | planned | – | first line of the objective tracker |
| Interaction ("[E] Fries stand") | partly (lift, interiors) | per feature | one prompt style bottom centre |
| Notifications (phone, rent, tip) | planned | – | toasts slide in on the right, NivOS icon |
| Witness / camera warning | planned | – | eye icon at the screen edge in the direction |

## 2. Layout

```
┌──────────────────────────────────────────────────────────────┐
│ PROFILE            SHIFT BAR (only while working)   CLOCK·CR │
│ name, title                                         HEAT     │
│ standing/cred                                                │
│ needs                                          OBJECTIVES    │
│                                                (max 3 lines) │
│                                                TOASTS        │
│                                                              │
│ CHAT                [E] INTERACTION              MINIMAP     │
│                                                  + VEHICLE   │
└──────────────────────────────────────────────────────────────┘
```

Rules:

1. **Corners only.** The centre stays free for the city; only the interaction prompt and the
   mini-game may sit near it.
2. **Quiet by default, loud when it matters.** Values that are fine are dim (`UI_TEXT_DIM`);
   a change flashes in its neon colour for 1.5 s. Needs only appear when below 30 %.
3. **One colour per meaning** (from `NeonPalette`): yellow = money and "look here", green =
   standing/legal, pink = street cred/shady, orange/red = heat and danger, cyan = the route on maps.
   Symbols and headings are bluish violet (`NeonMenuStyle.heading_color`). Frames never carry a
   colour of their own.
4. **One style with the menus:** every panel is the violet-to-blue glass of `NeonMenuBg`
   (`HudParts.set_glass`; kinds `HUD` and, in Neon, `HUD_GLOW`), every button comes from
   `NeonMenuStyle`. Flat boxes (`NeonMenuStyle.box/panel/card/field`, `NeonGlassStyle.glass`) take
   the same colours from `NeonMenuColors`; hover and "chosen" are always violet, never cyan. No own
   `StyleBoxFlat` in feature code. Font is IBM Plex Sans; Plex Mono only on key caps.
   Keys are always `KeyCap`s (square for single letters, the letter centred by its cap height,
   `KeyCapLabel`); what the game says in passing is a `HudToast`; "press E" is an `ActionPrompt`.
   `tools/dev/bilder/stiltafel_shot.tscn` shows all building blocks on one picture.
5. **Situational blocks:** vehicle cluster only in the car, shift bar only during a shift, heat only
   above 0, network badge only when hosting or connected.
6. **Display only.** Every block reads from `ClientState`, no logic in GDScript beyond formatting
   ([logic in Rust](../tech/ARCHITECTURE.md)).
7. **Scalable:** a "HUD size" (75–150 %) and "HUD opacity" setting, and a key (F1) to hide it for
   screenshots.

## 3. Implementation steps

1. Done: `HudView` with three styles, setting `display.hud_style`.
2. Floating "+CR" labels; the I/J/K cards drawn in the chosen style.
3. Goal list with more than one line (next purchase goal, rent).
4. Done: `ActionPrompt` as one shared component for all features, `HudToast` for notices.
5. `VehicleCluster` (speed, indicators, battery) and `Minimap` (top view render or road graph).
6. `HeatMeter` once heat exists.
7. Windows (I/J/K) moved onto `HudFrame` with tabs and gamepad navigation.

## 4. Controller mode

With a pad (or always, setting `controls.pad_hud`) the HUD switches to its pad layout, see
[CONTROLLER.md](CONTROLLER.md): `PadDock` (a D-pad cross with ← orders, → inventory, ↓ map,
↑ chat and Start) replaces the mouse menu buttons bottom right, the I/J/K cards show the pad
button in their title chip and pad buttons in their hints, the navi map shows its pad help, and
`PadHud` turns pad presses into the keys of the open window.

## City map

`Minimap`, `NaviMap` (M) and `TaxiMap` draw the same `CityMapData` (`src/ui/citymap/`): it is built once
when the world is ready, from the street plan, the houses, the water and the map file, so own maps look
the same. Rust (`native/rust/src/city_map`) turns lines and areas into one mesh and the water into a
distance picture; `CityMapShapes` holds widths and colours, `MapPalette` the colours.

`CityMapSurface` renders the mesh into a picture and only again when the view changes. The minimap turns
and moves its picture and renews it after 35 % of its radius or a zoom.

`MapPins.KINDS` lists the kinds of places with icon and colour, `MapWords` the words in German and
English. A new kind needs one row in each and a call of `CityMapData.add_spots`.

Close up the houses of the big map and the taxi map grow a front with lit windows
(`city_map/houses.rs`, faded in by `city_line.gdshader`); the minimap and the whole city stay flat. A
roof ends at the next street at the latest, the rest of the height comes out of the depth of the house.
Near places join into one pin (`MapPins.groups`), a click on it zooms in. `CityMapWindow.free_area` is
the part of the screen without panels; the city opens inside it.
