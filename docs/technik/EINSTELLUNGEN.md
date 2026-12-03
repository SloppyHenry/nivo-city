# Einstellungen: vollständiger Katalog

Verbindliche Liste aller Optionen. Gespeichert in `user://settings.cfg` (`ConfigFile`, Sektionen `display`, `graphics`, `audio`, `controls`, `network`).
Spalte **wirkt ab** = Phase, ab der die Option sichtbare Wirkung hat. Gespeichert und im Menü bedienbar sind **alle Optionen schon ab Phase 1**.

## Reiter „Anzeige“ (`display`), angewendet von `DisplayApplier`

| Schlüssel | UI-Text | Typ / Werte | Standard | Wirkung | wirkt ab |
|---|---|---|---|---|---|
| `window_mode` | Fenstermodus | `WINDOWED` „Fenster“, `BORDERLESS` „Rahmenloses Fenster“, `FULLSCREEN` „Vollbild“, `EXCLUSIVE` „Exklusives Vollbild“ | `WINDOWED` | `DisplayServer.window_set_mode()` + Flag `WINDOW_FLAG_BORDERLESS` | 1 |
| `screen` | Bildschirm | `-1` = aktueller, sonst Index `0..screen_count-1` (Liste mit Namen „Bildschirm 1 (2560×1440, 144 Hz)“) | `-1` | `DisplayServer.window_set_current_screen()` | 1 |
| `resolution` | Auflösung | `Vector2i` aus `RESOLUTIONS` = 1280×720, 1600×900, 1920×1080, 2560×1440, 3840×2160; gefiltert auf ≤ Bildschirmgröße | 1280×720 | Fenstergröße, danach zentrieren. Im Vollbild ausgegraut (Vollbild nutzt die native Auflösung) | 1 |
| `vsync` | V-Sync | `DISABLED` „Aus“, `ENABLED` „An“, `ADAPTIVE` „Adaptiv“, `MAILBOX` „Mailbox“ | `ENABLED` | `DisplayServer.window_set_vsync_mode()` | 1 |
| `max_fps` | Bildrate begrenzen | `-1` „Bildwiederholrate des Monitors (xx Hz)“, `30`, `60`, `90`, `120`, `144`, `165`, `240`, `0` „Unbegrenzt“ | `-1` | `Engine.max_fps`. Bei `-1`: `roundi(DisplayServer.screen_get_refresh_rate())`, Fallback 60 | 1 |
| `show_fps` | FPS anzeigen | bool | `false` | kleines Overlay oben rechts (`FpsOverlay`) | 1 |
| `brightness` | Helligkeit | float 0.5–1.5, Schritt 0.05 | `1.0` | `Environment.adjustment_brightness` | 1 (Platzhalter-Welt) |
| `contrast` | Kontrast | float 0.5–1.5 | `1.0` | `Environment.adjustment_contrast` | 1 |
| `saturation` | Sättigung | float 0.0–2.0 | `1.0` | `Environment.adjustment_saturation` | 1 |

**Sicherheitsabfrage:** Ändern sich `window_mode`, `screen` oder `resolution`, erscheint `ConfirmDisplayDialog`: „Anzeige beibehalten? Zurücksetzen in 10 …“. Ohne Bestätigung werden die alten Werte nach 10 s wiederhergestellt.

## Reiter „Grafik“ (`graphics`), angewendet von `NightEnvironment`, `PixelViewport` und später `LightBudget`

| Schlüssel | UI-Text | Typ / Werte | Standard | Wirkung | wirkt ab |
|---|---|---|---|---|---|
| `preset` | Voreinstellung | `LOW` „Niedrig“, `MEDIUM` „Mittel“, `HIGH` „Hoch“, `ULTRA` „Ultra“, `CUSTOM` „Benutzerdefiniert“ | `HIGH` | setzt die Preset-Werte (Tabelle unten). Wird automatisch zu `CUSTOM`, sobald eine Preset-Option abweicht (`GraphicsPresets.detect()`) | 1 |
| `render_height` | Pixelgröße (Render-Auflösung) | 180 „Sehr grob“, 270 „Grob“, 360 „Standard“, 540 „Fein“, 720 „Sehr fein“; Breite = Höhe × Seitenverhältnis des Fensters | 360 | Größe des `SubViewport` der Welt (siehe ARCHITEKTUR 6) | 1 |
| `glow` | Neon-Glow | float 0.0–2.0 | `1.0` | `Environment.glow_intensity` (× Basiswert) | 1 |
| `fog` | Nebel | float 0.0–1.0 (UI in %) | `0.4` | Tiefen-Nebel bis `Camera3D.far`: `Environment.fog_density = min(1, fog × FOG_AMOUNT_PER_SETTING)` (Konstante in `NightEnvironment`; Standard 0,4 = an der fernen Ebene voll) | 1 |
| `volumetric_fog` | Volumetrischer Nebel | bool | `false` | `Environment.volumetric_fog_enabled` (Lichtkegel im Dunst) | 1 |
| `light_quality` | Beleuchtung | `LOW` „Niedrig (8)“, `MEDIUM` „Mittel (16)“, `HIGH` „Hoch (24)“, `ULTRA` „Ultra (40)“ = max. gleichzeitig aktive echte Lichter | `HIGH` | `LightBudget` schaltet nur die N kameranächsten `OmniLight3D` ein, Rest nur Emission | 4 |
| `shadows` | Schatten | `OFF`, `LOW`, `HIGH` | `LOW` | Mondlicht-Schatten (LOW), zusätzlich Schatten der 4 nächsten Laternen (HIGH); Shadow-Atlas-Größe | 2 |
| `ssao` | Umgebungsverdeckung | bool | `true` | `Environment.ssao_enabled` | 1 |
| `ssr` | Spiegelungen (nasse Straße) | bool | `false` | `Environment.ssr_enabled` | 3 |
| `view_distance` | Sichtweite | `NEAR`, `MEDIUM`, `FAR` | `FAR` | `Camera3D.far` und LOD-Distanzen | 2 |
| `citizen_density` | Bevölkerung | float 0.25–1.0 (UI in %) | `1.0` | aktive Bürger = `roundi(CityConfig.max_citizens × Wert)` | 6 |
| `traffic_density` | Verkehr | float 0.25–1.0 | `1.0` | aktive KI-Autos | 8 |
| `fov` | Sichtfeld | int 60–100 (Grad) | `75` | `Camera3D.fov` | 1 (Platzhalter-Welt) |
| `scanlines` | Scanlines (Retro) | bool | `false` | Vollbild-Shader-Overlay über der Welt | 1 |

### Presets (`GraphicsPresets`)

Presets setzen **nur** diese Spalten. Glow, Nebel, Helligkeit, Sichtfeld und Scanlines sind Geschmackssache und bleiben, wie sie sind.

| | render_height | light_quality | shadows | ssao | ssr | volumetric_fog | view_distance | citizen_density | traffic_density |
|---|---|---|---|---|---|---|---|---|---|
| `LOW` | 270 | LOW | OFF | false | false | false | NEAR | 0.4 | 0.4 |
| `MEDIUM` | 360 | MEDIUM | LOW | false | false | false | MEDIUM | 0.7 | 0.7 |
| `HIGH` | 360 | HIGH | LOW | true | false | false | FAR | 1.0 | 1.0 |
| `ULTRA` | 540 | ULTRA | HIGH | true | true | true | FAR | 1.0 | 1.0 |

## Reiter „Audio“ (`audio`), angewendet von `AudioApplier`

| Schlüssel | UI-Text | Bus | Standard |
|---|---|---|---|
| `master` | Gesamtlautstärke | `Master` | 0.8 |
| `music` | Musik | `Music` | 0.0 |
| `sfx` | Effekte | `SFX` | 0.8 |
| `ambience` | Stadtgeräusche | `Ambience` | 0.6 |
| `mute_unfocused` | Stumm im Hintergrund | – (bool) | `true` |

Alle Lautstärken float 0.0–1.0, UI in %, Umrechnung `linear_to_db()`. Bei 0 wird der Bus stummgeschaltet (`set_bus_mute`).

## Reiter „Steuerung“ (`controls`), gelesen von `AvatarController`

| Schlüssel | UI-Text | Typ / Werte | Standard | Wirkung | wirkt ab |
|---|---|---|---|---|---|
| `look_sensitivity` | Kamera-Empfindlichkeit | float 0.25–3.0, Schritt 0.05 (UI in %) | `1.0` | Drehtempo der Kamera zu Fuß (Maus und rechter Stick) | G2 |
| `invert_y` | Y-Achse umkehren | bool | `false` | Hoch/runter beim Umsehen vertauscht | G2 |

## Bedienung im Menü

- Reiter wechseln: Maus, **Q / E**, Gamepad **LB / RB** (Aktionen `ui_tab_previous` / `ui_tab_next` sind in `project.godot` angelegt)
- Jede Änderung wirkt **sofort** (Live-Vorschau). Gespeichert wird beim Schließen.
- Fußzeile: **„Standard“** (setzt den aktuellen Reiter auf die Defaults zurück) und **„Zurück“** (`ui_cancel`)
- Ausgegraute Optionen zeigen per Tooltip, warum (z. B. „Im Vollbild nicht verfügbar“)
- Optionen, die erst in einer späteren Phase wirken, sind trotzdem bedienbar. Tooltip: „Wirkt, sobald die Stadt da ist“

## Sektion „network“ (`network`), bedient im Hauptmenü unter „Mehrspieler“

Kein eigener Reiter im Einstellungsmenü. Ab G1b.

| Schlüssel | UI-Text | Typ / Werte | Standard | Wirkung |
|---|---|---|---|---|
| `player_name` | Name | Text, 3–16 Zeichen (`PlayerName`) | `Gast` | Name in der Runde, vorläufige Kennung beim Server |
| `address` | Adresse | Text, höchstens 255 Zeichen | `127.0.0.1` | Ziel beim Beitreten |
| `port` | Port | int 1024–65535 | `24560` | Port beim Hosten und Beitreten |
| `directory_url` | Serverliste | Text, `http://` oder `https://`, höchstens 255 Zeichen, leer = keine | leer | Adresse der öffentlichen Serverliste für „Server suchen“ (G1e) |
