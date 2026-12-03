# Architektur – Neon Pixel City

Dieses Dokument ist **verbindlich**. Wer davon abweichen will, fragt vorher.

## 1. Leitprinzipien

1. **Feature-Ordner statt Typ-Ordner.** Szene (`.tscn`) und Skript (`.gd`) liegen nebeneinander im Ordner ihres Features.
2. **Komposition vor Vererbung.** Kleine Komponenten-Nodes mit genau einer Aufgabe, keine „God-Objects“.
3. **Signal hoch, Aufruf runter.** Ein Node ruft Methoden nur bei seinen **Kindern** auf. Nach oben oder zur Seite meldet er sich über **Signale**. Systemweite Ereignisse laufen über den `EventBus`.
4. **Daten in Resources.** Konfiguration und Varianten (Bürger-Profile, Gebäudestile, Ampelzeiten) sind `Resource`-Klassen mit `@export`-Feldern (`.tres`-Dateien in `res://resources/`), nicht im Code verstreut.
5. **Prozedural und deterministisch.** Die Stadt wird aus einem `seed` generiert. Gleicher Seed, gleiche Stadt. Zufall gibt es nur über eine übergebene `RandomNumberGenerator`-Instanz, nie über das globale `randf()`.
6. **Logik getrennt von Darstellung.** Regeln (Ampelphasen, Wegfindung, „darf ich gehen?“) sind reine Klassen (`RefCounted`) ohne Node-Abhängigkeit und deshalb testbar. Nodes zeigen nur an und leiten weiter.

## 2. Ordnerstruktur

```
res://
├── project.godot
├── src/
│   ├── autoload/          # NUR die 3 erlaubten Singletons (siehe 3.)
│   ├── avatar/            # Figur (G2): Avatar, AvatarMotion (Clips), LookModifier, MonitorFace
│   │   ├── build/         # PartExtractor (Teile aus den GLBs auf ein Skelett), AvatarColors
│   │   └── data/          # AvatarConfig, AvatarCatalog, AvatarGenerator, AvatarCheck (Prüfung), AvatarProfile, AvatarStore (`user://avatar.json`)
│   ├── core/              # Querschnitt: Palette, StateMachine, Hilfsfunktionen
│   │   └── settings/      # Einstellungs-Daten (testbar), Presets, Applier
│   ├── game/              # Spielsitzung: Pause, Spielstände, NetSession, MapMatch
│   │   ├── net/           # GameMessage, GameLink, LocalLink, NetLink, NetServer, NetTls, ServerAddress, PlayerName
│   │   ├── server/        # ServerCore, ServerHub, JoinRules, PlayerToken, ServerSections, ProfileBroadcast, WorldStore (reine Logik); GameHost, DedicatedServer (Nodes)
│   │   └── client/        # GameClient, ClientState, ServerTime, TokenStore, JoinProbe, RemotePlayers/RemotePlayer (Mitspieler zu Fuß als Avatar, im Auto als Auto)
│   ├── ui/
│   │   ├── components/    # wiederverwendbar: NeonButton, Setting-Rows, Dialoge, FPS-Overlay, Theme
│   │   ├── avatar_editor/ # AvatarEditor (Bild für neues Spiel, Pause und Mehrspieler), Bühne, Kategorien, NewGameFlow (Editor → Karte)
│   │   ├── main_menu/     # main_menu.tscn + main_menu.gd
│   │   └── settings_menu/ # settings_menu.tscn + settings_menu.gd
│   ├── world/
│   │   ├── world.tscn     # Wurzel der Spielwelt (ab Phase 2)
│   │   ├── assets/        # GLB-Pipeline (ab A0): GlbMeta, GlbFlattener, AssetTheme, PlantMotion
│   │   ├── environment/   # PixelViewport, NightEnvironment (Himmel, Nebel, Glow), Scanlines
│   │   ├── streets/       # ab S1: GroundHeight, StreetPlanData, StreetGraph, BlockFinder/BlockIslands (Straßennetz aus der Vorlage, höhenfähig), PathMesher/PathTextures (Park-, Schotter-, Waldwege, Kies- und Erdmuster), BridgeMesher (Brücken); `rules/`: StreetRules (Parameter), StreetNormalizer/StreetCurves (Netzregeln, Kurven), StreetGap/StreetNodeShape/StreetCluster/StreetPolygons (Kreuzungsmodell), StreetChecker/StreetMeshCheck/StreetReport (Regelprüfung, siehe `docs/technik/STRASSENREGELN.md`)
│   │   ├── voxel/         # VoxelModel (Resource) + VoxelMeshBuilder
│   │   ├── city/          # CityConfig, CityBuildings, Block-/Insel-/Park-Planer (GLB-Gebäude)
│   │   ├── streets/       # StreetPlanData, StreetGraph, StreetBuilder, Knotenflächen, Markierungen
│   │   ├── life/          # CityLife: Laternen, Ampeln, Möbel, Schilder, Verkehr, Bürger:innen
│   │   ├── roads/         # RoadTextures (Asphalt, Pflaster)
│   │   ├── traffic/       # TrafficLightController, TrafficLight, Crosswalk
│   │   └── props/         # StreetLamp, NeonSign, Bänke, Hydranten …
│   ├── build/             # Bau-Modus (B2): BuildMode, BuildCamera, Fernstufe, Plan, Dock, Verlauf; Szene build_world.tscn erbt world.tscn
│   │   └── roads/         # Straßenbau (B3): Netz-Bearbeitung, Kachel-Neubau (Zellen, Teilplan), Sofortbild, Werkzeuge
│   ├── actors/
│   │   ├── citizens/      # Citizen, CitizenProfile, CitizenBody, States
│   │   ├── dogs/          # Dog, DogProfile, Leash
│   │   └── vehicles/      # (Phase 8) KI-Autos
│   └── player/            # fahrbares Auto, Spielfigur zu Fuß, Moduswechsel Vogel/Fuß/Auto
├── resources/
│   ├── config/            # city_config_default.tres, traffic_timing.tres …
│   ├── world/             # world_map.json + heightmap.f32 (Export, unveränderlich)
│   └── profiles/          # vordefinierte Bürger-/Hundeprofile (optional)
├── assets/                # Rohdaten: fonts, audio, shaders, textures + models/ (eigene GLBs via LFS, ab A0)
├── tests/                 # test_runner.gd, test_case.gd, unit/test_*.gd
├── tools/                 # check.sh, parse_all.gd, fetch_fonts.sh; server/: Export und Container-Lauf
├── deploy/                # Dockerfile, docker-compose.yml, Caddyfile (docs/server/SERVER.md)
└── docs/                  # dieses und weitere Dokumente
```

## 3. Autoloads (Singletons): genau drei

| Name | Datei | Aufgabe | Verboten |
|---|---|---|---|
| `EventBus` | `src/autoload/event_bus.gd` | Nur `signal`-Deklarationen für systemweite Ereignisse | Keine Logik, keine Variablen |
| `Settings` | `src/autoload/settings.gd` | Einstellungen laden, speichern (`user://settings.cfg`), Anzeige und Audio anwenden (über `DisplayApplier`/`AudioApplier`); Signal `changed(section)`. Katalog: `docs/technik/EINSTELLUNGEN.md` | Kein UI-Code, kein Zugriff auf die Welt |
| `SceneRouter` | `src/autoload/scene_router.gd` | Szenenwechsel mit Überblendung (`go_to(scene_path)`), zentrale Pfad-Konstanten, globales Overlay (Fade, FPS-Anzeige) | Keine Spiellogik |

Ein weiteres Autoload gibt es nur nach Rückfrage.

## 4. Szenenfluss

```
main_menu.tscn ──Start──► NewGameFlow (Editor → Karte) ──► build_world.tscn (spielen)
     │  ▲                              │
     │  └───────────Esc / Zurück───────┘
     ├──Einstellungen──► settings_menu.tscn (als Overlay-Instanz, kein Szenenwechsel)
     └──Beenden───────► get_tree().quit()
```

### Server und Client (G1, G1b)

Client und Server reden nur über Nachrichten (`GameLink`). Drei Startarten mit demselben Code:

| Startart | Server | Spieler im Prozess | Gäste |
|---|---|---|---|
| Einzelspieler | `GameHost` in der Welt | `LocalLink` | – |
| Listen-Server (Mehrspieler → Hosten) | `GameHost` in der Welt, lauscht, sobald sie steht | `LocalLink` | `NetLink` |
| Dediziert (`-- --server`) | `dedicated_server.tscn`, keine Welt | – | `NetLink` |

Im Mehrspieler speichert nur der Server (`user://server/<welt>/welt.json`).

### Avatar-Profil (G2)

`AvatarConfig.to_dict()` geht als Wunsch mit `hallo` bzw. `avatar_aendern` an den Server. Er prüft es (`AvatarCheck`: bekannte Teile, Farbindizes, Größe), speichert es im Spielerdatensatz, schickt dem Spieler den neuen Zustand und allen anderen `profil`. Figuren (eigene und Mitspieler) zeigen nur, was der Server bestätigt hat. Teile liegen in `assets/models/menschen/` (`docs/technik/AVATAR_ASSETS.md`) und werden bei Bedarf geladen; der Ordner zählt nicht zu den Gebäudemodellen (`BuildingAssets.FIGURE_GROUP`).

Anmeldung ohne Passwort (G1c): Beim ersten Beitritt eines Namens vergibt der Server ein Token (`willkommen.token`), speichert nur dessen Hash und verlangt es danach in `hallo.token`. Der Client merkt es in `user://server_tokens.json`.

## 5. Weltsysteme (ab Phase 2): Zuständigkeiten

| System | Klasse(n) | Kennt | Kennt NICHT |
|---|---|---|---|
| Straßenplan (ab S1) | `StreetPlanData`, `StreetGraph`, `BlockFinder` (rein) | `resources/city/street_plan.json` | Nodes, Rendering |
| Stadtgenerierung | `StreetBuilder`, `CityBuildings`, `CityLife` | StreetGraph, GLB-Planer | Bürger, Autos direkt |
| Straßennetz | `StreetGraph`, `StreetSpans`, `LaneNet` (Spuren, Abbiegewege), `GraphSidewalks`/`SidewalkGraph` | Geometrie, Knoten/Kanten | Ampelzustände |
| Ampeln | `TrafficPhaseModel` (rein, testbar), `TrafficLightController` (Node), `TrafficLight`, `PedestrianSignal` | Phasen, Zeiten | Wer wartet |
| Zebrastreifen | `Crosswalk` | eigene Fläche, „wer ist drauf“ | Ampellogik |
| Bürger | `Citizen` (Node3D), `CitizenProfile` (Resource), `CitizenBody` (Voxel-Mesh), `CitizenBrain` (StateMachine) | SidewalkGraph, fragt Ampel/Zebrastreifen über Interface | Autos direkt |
| Hunde | `Dog`, `DogProfile`, `Leash` | ihren Besitzer (Ziel-Node) | Verkehr |
| Fahrzeuge (Phase 8) | `Vehicle`, `VehicleAI`, `PlayerCar` | Lanes, Ampeln, Crosswalk-Belegung | Bürger-Interna |

**Verkehrsregel-Schnittstelle** (verhindert Kreuzabhängigkeiten): Bürger und Autos fragen nur
`TrafficLightController.can_pedestrian_start(crossing_id, needed_seconds) -> bool`,
`TrafficLightController.get_vehicle_signal(approach_id) -> Signal` und
`Crosswalk.is_occupied() -> bool`. Mehr nicht.

## 6. Rendering-Pipeline (Pixel-Look)

```
Fenster (z. B. 1920×1080)
├── UI  ── Basis 640×360, Stretch canvas_items + expand, ganzzahlig skaliert → immer scharf
└── PixelViewport (Control, Full Rect)
    ├── TextureRect (Filter NEAREST) ← zeigt die Textur des SubViewports, hart hochskaliert
    └── SubViewport, Größe = render_height × Fenster-Seitenverhältnis (Standard 640×360)
        └── 3D-Welt (NightEnvironment, Kamera, Stadt …)
```

- Die **Pixelgröße** (`graphics.render_height`: 180/270/360/540/720) ändert nur den SubViewport, nicht die UI. Die Welt bleibt so in jeder Fenstergröße und jedem Seitenverhältnis gleichmäßig pixelig.
- `project.godot`: UI-Basis 640×360, Stretch `canvas_items`, Aspekt `expand`, Skalierung `integer`, Texturfilter `nearest`.
- Renderer **Forward+** (viele Lichter, Glow, SSAO, SSR, volumetrischer Nebel).
- `NightEnvironment` (WorldEnvironment): Hintergrund `NeonPalette.NIGHT_SKY`, Glow an (HDR-Threshold ≈ 0.9), dezenter Tiefennebel in `NeonPalette.FOG` (Referenz Mockup: exponentiell, Dichte ≈ 0,0085: die Ferne verschwimmt, die Kreuzung bleibt klar), Tonemap ACES, Adjustments für Helligkeit, Kontrast und Sättigung. Alle diese Werte kommen aus `Settings.data.graphics`/`display` (siehe `docs/technik/EINSTELLUNGEN.md`).
- Leuchtende Flächen: `StandardMaterial3D` mit `emission_enabled = true`, `emission_energy_multiplier` 2–5. Kein echtes Licht pro Fenster!
- Echte `OmniLight3D` nur für Laternen in Kameranähe. `LightBudget` (Phase 4) schaltet nur die N nächsten ein, N = Lichtbudget aus `graphics.light_quality` (8/16/24/40). Der Rest leuchtet nur per Emission.
- Wiederholte Objekte (Laternen, Fensterraster, Markierungen) über `MultiMeshInstance3D`.

## 7. Performance-Budgets (Zielhardware: Apple Silicon / Mittelklasse-PC)

| Was | Budget |
|---|---|
| FPS im Menü und in der Welt | ≥ 60 |
| Draw Calls in der Welt | < 2000 |
| Aktive Bürger | `CityConfig.max_citizens` (60) × `graphics.citizen_density` |
| Echte Lichter | je nach `light_quality` 8 / 16 / 24 / 40 |
| Generierungszeit Stadt | < 2 s |
