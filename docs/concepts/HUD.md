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
Neon and Gedämpft (colours from `HudLook`), `HudPlain` draws Schlicht. Built so far: profile with
name, standing and street cred; clock, cash and bank; the next goal (taken order or open offers);
the running shift with progress. Everything else in the table below follows with its system. Base resolution 640×360 like the rest of the UI, every size below is
in UI pixels.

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
| Battery / fuel | planned (NivOS 4: e-car) | – | ring in the vehicle cluster |
| Navigation / minimap | built | `Minimap`, `NaviMap` (M) | round minimap bottom right, route in cyan |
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
3. **One colour per meaning** (from `NeonPalette`): cyan = navigation/system, yellow = money,
   green = standing/legal, pink = street cred/shady, orange/red = heat and danger, violet = social
   (chat, contacts, NivOS).
4. **One frame style:** dark panel `SIGN_PANEL` at 85 %, 1 px neon border, a 2 px cut corner top
   left like a neon sign. Fonts: Silkscreen for labels and headings, IBM Plex Mono for numbers.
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
4. `InteractionPrompt` as one shared component for all features.
5. `VehicleCluster` (speed, indicators, battery) and `Minimap` (top view render or road graph).
6. `ToastStack` for notifications, `HeatMeter` once heat exists.
7. Windows (I/J/K) moved onto `HudFrame` with tabs and gamepad navigation.
