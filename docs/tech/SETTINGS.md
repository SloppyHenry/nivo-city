# Settings catalogue

All options, stored in `user://settings.cfg` (`ConfigFile`, sections `display`, `graphics`,
`audio`, `controls`, `network`). The "UI label" column shows the in-game (German) label.

## Tab "Anzeige" (`display`), applied by `DisplayApplier`

| Key | UI label | Type / values | Default | Effect |
|---|---|---|---|---|
| `window_mode` | Fenstermodus | `WINDOWED`, `BORDERLESS`, `FULLSCREEN`, `EXCLUSIVE` | `WINDOWED` | `DisplayServer.window_set_mode()` + flag `WINDOW_FLAG_BORDERLESS` |
| `screen` | Bildschirm | `-1` = current, otherwise index `0..screen_count-1` (listed with name, resolution and refresh rate) | `-1` | `DisplayServer.window_set_current_screen()` |
| `resolution` | Auflösung | `Vector2i` from `RESOLUTIONS` = 1280×720, 1600×900, 1920×1080, 2560×1440, 3840×2160; filtered to ≤ screen size | 1280×720 | Window size, then centered. Disabled in fullscreen (uses the native resolution) |
| `vsync` | V-Sync | `DISABLED`, `ENABLED`, `ADAPTIVE`, `MAILBOX` | `ENABLED` | `DisplayServer.window_set_vsync_mode()` |
| `max_fps` | Bildrate begrenzen | `-1` = monitor refresh rate, `30`, `60`, `90`, `120`, `144`, `165`, `240`, `0` = unlimited | `-1` | `Engine.max_fps`. With `-1`: `roundi(DisplayServer.screen_get_refresh_rate())`, fallback 60 |
| `show_fps` | FPS anzeigen | bool | `false` | Small overlay in the top right (`FpsOverlay`) |
| `show_speedometer` | Tacho beim Fahren | bool | `true` | Speed display while driving (`Speedometer`) |
| `speedometer_style` | Tacho-Stil | one of `SpeedoStyles.IDS` | `SpeedoStyles.DEFAULT` | Face of the speed display (`SpeedoFace`) |
| `hud_style` | HUD-Stil | `NEON`, `GEDAEMPFT`, `SCHLICHT` | `GEDAEMPFT` | Look of the in-game HUD (`HudView`), see `docs/concepts/HUD.md` |
| `show_route_band` | Navi-Linie auf der Straße | bool | `true` | Navigation route as a glowing line on the road (`MobilView`) |
| `reduce_flashing` | Blitzlicht reduzieren | bool | `false` | Light shows in clubs swell slowly instead of flashing (`LightShow`); without it they never flash more than three times a second |
| `language` | Sprache (Neustart) | `de`, `en` | `de` | Language for GLB building lettering and procedural neon signs (takes effect on restart) |
| `brightness` | Helligkeit | float 0.5–1.5, step 0.05 | `1.0` | `Environment.adjustment_brightness` |
| `contrast` | Kontrast | float 0.5–1.5 | `1.0` | `Environment.adjustment_contrast` |
| `saturation` | Sättigung | float 0.0–2.0 | `1.0` | `Environment.adjustment_saturation` |

**Safety prompt:** when `window_mode`, `screen` or `resolution` change, `ConfirmDisplayDialog`
asks whether to keep the new display settings. Without confirmation the old values come back after
10 seconds.

## Tab "Grafik" (`graphics`), applied by `NightEnvironment`, `PixelViewport` and `LightBudget`

| Key | UI label | Type / values | Default | Effect |
|---|---|---|---|---|
| `preset` | Voreinstellung | `LOW`, `MEDIUM`, `HIGH`, `ULTRA`, `CUSTOM` | `HIGH` | Applies the preset values (table below). Switches to `CUSTOM` as soon as a preset option differs (`GraphicsPresets.detect()`) |
| `render_height` | Pixelgröße | 180, 270, 360, 540, 720; width = height × window aspect ratio | 720 | Size of the world's `SubViewport` |
| `glow` | Neon-Glow | float 0.0–2.0 | `1.0` | `Environment.glow_intensity` (× base value); above 1 it rises faster and `glow_hdr_threshold` falls, so small lights far away glow too (`HazeOptions`) |
| `fog` | Nebel | float 0.0–1.0 (UI in %) | `0.4` | Depth fog up to `Camera3D.far`. Up to 40 % `Environment.fog_density` grows, above that also `fog_depth_curve` shrinks (the haze comes closer), `fog_light_energy` grows (the haze catches the city light) and the sky fades in too. The weather multiplies the density (`WeatherView`) |
| `volumetric_fog` | Volumetrischer Nebel | bool | `false` | `Environment.volumetric_fog_enabled` (light cones in the haze) |
| `light_quality` | Beleuchtung | `LOW` (8), `MEDIUM` (16), `HIGH` (24), `ULTRA` (40) = max. real lights at once | `HIGH` | `LightBudget` only enables the N lights closest to the camera, the rest use emission only. From `MEDIUM` on, lamps, signs, shop windows and entrances light ground, walls, people and vehicles in their own color and relief (`StreetLight`), headlights, tail lights, indicators and blue lights of the cars do the same (`CarLight`), and the carriageway shows its grain and joints (`RoadRelief`); `LOW` keeps the cheap patches of light on the ground. From `HIGH` on the joints of sidewalks and squares are really deep near the camera (`PavingRelief`), `MEDIUM` only keeps their slopes, `LOW` goes without |
| `shadows` | Schatten | `OFF`, `LOW`, `HIGH` | `LOW` | Moonlight shadows (LOW), farther moonlight shadows plus those of the 4 nearest street lamps (HIGH, `LightBudget`) |
| `ssao` | Umgebungsverdeckung | bool | `true` | `Environment.ssao_enabled` |
| `ssr` | Spiegelungen | bool | `true` | `Environment.ssr_enabled` (neon reflections on the wet streets); with `light_quality` `ULTRA` also the traced water reflections |
| `view_distance` | Sichtweite | `NEAR`, `MEDIUM`, `FAR` | `FAR` | `Camera3D.far`, end of the fog, LOD distances and parked cars |
| `citizen_density` | Bevölkerung | float 0.25–1.0 (UI in %) | `1.0` | Active pedestrians = `roundi(CityConfig.max_citizens × value)`; applied in the running game by `DensityControl`. Guests see the host's people |
| `traffic_density` | Verkehr | float 0.25–1.0 | `1.0` | Active AI cars; applied in the running game by `DensityControl`. Guests see the host's cars |
| `fov` | Sichtfeld | int 60–100 (degrees) | `75` | `Camera3D.fov` |
| `scanlines` | Scanlines | bool | `false` | Full-screen shader overlay on the world |

### Presets (`GraphicsPresets`)

Presets only set these columns. Glow, fog, brightness, field of view and scanlines are a matter of
taste and stay as they are.

| | render_height | light_quality | shadows | ssao | ssr | volumetric_fog | view_distance | citizen_density | traffic_density |
|---|---|---|---|---|---|---|---|---|---|
| `LOW` | 270 | LOW | OFF | false | false | false | NEAR | 0.4 | 0.4 |
| `MEDIUM` | 360 | MEDIUM | LOW | false | false | false | MEDIUM | 0.7 | 0.7 |
| `HIGH` | 720 | HIGH | LOW | true | true | false | FAR | 1.0 | 1.0 |
| `ULTRA` | 720 | ULTRA | HIGH | true | true | true | FAR | 1.0 | 1.0 |

## Tab "Audio" (`audio`), applied by `AudioApplier`

| Key | UI label | Bus | Default |
|---|---|---|---|
| `master` | Gesamtlautstärke | `Master` | 0.8 |
| `music` | Musik | `Music` | 0.0 |
| `sfx` | Effekte | `SFX` | 0.8 |
| `ambience` | Stadtgeräusche | `Ambience` | 0.6 |
| `other_cars` | Musik aus fremden Autos | `AutoMusik` (in a running game) | 0.5 |
| `mute_unfocused` | Stumm im Hintergrund | – (bool) | `true` |

All volumes are floats 0.0–1.0, shown in %, converted with `linear_to_db()`. At 0 the bus is muted
(`set_bus_mute`).

## Tab "Steuerung" (`controls`), applied by `ControlsApplier`, read by `AvatarController`, `GyroLook`, `PadRumble`, `PadMode`

Two sections, "Maus & Tastatur" and "Controller & Steam Deck" (the latter starts with the detected
pad, e.g. "Erkannt: Steam Deck · Gyro und Trackpads über Steam Input", and ends with the pad layout
in the names of the pad in use). Concept: `docs/concepts/CONTROLLER.md`.

| Key | UI label | Type / values | Default | Effect |
|---|---|---|---|---|
| `look_sensitivity` | Kamera-Empfindlichkeit | float 0.25–3.0, step 0.05 (UI in %) | `1.0` | Camera turn speed on foot with the mouse |
| `invert_y` | Y-Achse umkehren | bool | `false` | Inverts up/down when looking around with the mouse |
| `pad_look_sensitivity` | Stick-Empfindlichkeit | float 0.25–3.0, step 0.05 (UI in %) | `1.0` | Camera turn speed on foot with the right stick |
| `pad_invert_y` | Y-Achse umkehren (Controller) | bool | `false` | Inverts up/down for the right stick and the gyro |
| `pad_deadzone` | Stick-Totzone | float 0.05–0.4, step 0.01 (UI in %) | `0.2` | `InputMap.action_set_deadzone()` of all stick actions (walk, look, steer, camera) |
| `gyro` | Gyro-Steuerung (zu Fuß) | bool | `false` (`true` on first start on a Steam Deck) | Look around by tilting pads whose motion sensors Godot reads (DualSense, Switch Pro, Deck without Steam Input). Disabled with a tooltip if the pad reports none |
| `gyro_sensitivity` | Gyro-Empfindlichkeit | float 0.5–4.0, step 0.1 (UI in %) | `1.5` | Camera turn per pad turn |
| `vibration` | Vibration | float 0.0–1.0, step 0.05 (UI in %) | `0.7` | Rumble strength (car hits); 0 = off. Changing it gives a test pulse |
| `prompts` | Tastensymbole | `AUTO`, `XBOX`, `PLAYSTATION`, `NINTENDO`, `DECK` | `AUTO` | Button names in all pad prompts (`PadGlyphs`); AUTO = from the pad in use, Deck on a Steam Deck |
| `pad_hud` | Controller-HUD | `AUTO`, `ALWAYS`, `NEVER` (Automatisch, Immer, Nie) | `AUTO` (`ALWAYS` on first start on a Steam Deck) | Pad prompts and pad HUD (`PadDock`, window hints) follow the last used device, always or never |
| `pad_buttons` | Belegung (Deck picture) | Dictionary physical button -> button whose job it does; regular buttons only swap among themselves, back buttons L4/L5/R4/R5 copy one; anything else gives `{}` | `{}` (default layout) | `ControlsApplier` rebinds every action, `PadBinds` maps raw pad presses and the prompts |
| `car_zoom` | – (mouse wheel, touchpad, RB) | float 0.6–2.0 | `1.0` | Distance of the camera behind cars, motorbikes, taxis and boats (`VehicleZoom`) |
| `big_zoom` | – (mouse wheel, touchpad, RB) | float 0.6–2.0 | `1.0` | The same for buses, trucks and other big vehicles |
| `car_camera_return` | Kamera schwenkt beim Fahren zurück | bool | `true` | The camera swings back behind the vehicle after a short drive without looking around (`CarHead`) |

## Menu behavior

- Switch tabs with the mouse, **Q / E**, or gamepad **LB / RB** (actions `ui_tab_previous` /
  `ui_tab_next` in `project.godot`).
- Every change applies **immediately** (live preview). Settings are saved when the menu closes.
- Left column: rows with the meta `option` show two pictures of the same spot, the reference and
  the chosen value (`SettingsCompare`, pictures in `assets/ui/settings/`, taken with
  `tools/dev/bilder/settings_shot.gd`). Audio, controls and phone app have none.
- `tests/unit/test_settings_used.gd` fails for an option that no code reads or that is missing here.
- Footer: **"Standard"** resets the current tab to its defaults, **"Zurück"** (`ui_cancel`) closes.
- Disabled options explain why in a tooltip (e.g. not available in fullscreen).

## Section `network`, used in the main menu under "Mehrspieler"

No tab of its own in the settings menu.

| Key | UI label | Type / values | Default | Effect |
|---|---|---|---|---|
| `player_name` | Name | text, 3–16 characters (`PlayerName`) | `Gast` | Name in the session |
| `address` | Adresse | text, at most 255 characters | `127.0.0.1` | Target when joining |
| `port` | Port | int 1024–65535 | `24560` | Port for hosting and joining |
| `directory_url` | Serverliste | text, `http://` or `https://`, at most 255 characters, empty = none | `https://nivo-game.de` | Address of the public server list for "Server suchen" |
| `relay_only` | – (only in the file) | bool | `false` | Remote access never connects directly, so the server does not see your IP address |
