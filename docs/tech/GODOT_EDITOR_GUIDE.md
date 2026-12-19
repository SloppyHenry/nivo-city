# Godot-Editor-Handbuch (Nivo City)

Nivo City erzeugt Straßen, Gebäude, Verkehr, Licht und Menüs zur Laufzeit prozedural.
Damit das gesamte Spiel trotzdem direkt im **Godot-4.8-Editor** sichtbar und manuell
bearbeitbar ist, bringt das Projekt das Plugin **Nivo City Editor** (`addons/nivo_editor`),
Live-`@tool`-Vorschauen, editierbare `.tres`-Ressourcen und 3D-Werkbänke unter `src/editor/` mit.

## 1. Einstieg im Godot-Editor

Nach dem Öffnen des Projekts erscheint links unten das Dock **„Nivo City“**
(falls ausgeblendet: `Projekt → Projekteinstellungen → Plugins → Nivo City Editor`).

Über das Dock öffnest du per 1-Klick alle wichtigen Szenen und Konfigurationen:

| Bereich | Szene / Datei | Wofür gedacht |
|---|---|---|
| Stadt-Werkbank (3D) | `src/editor/city_workbench.tscn` | Freier 3D-Viewport ohne SubViewport: Straßen, Gebäude, Himmel, Hand-Platzierungen bearbeiten & in `karte.json` speichern |
| Spielwelt | `src/world/world.tscn` | Echte Spielszene mit Live-3D-Vorschau im 3D- und 2D-Tab (`PixelViewport`) |
| UI & Menüs (2D) | `src/ui/main_menu/main_menu.tscn`, `settings_menu.tscn`, `loading_screen.tscn` | Menüs direkt mit echtem Neon-Glass-Theme und Icons im 2D-Editor anpassen |
| Fahrzeug-Studio | `src/editor/car_studio.tscn` | Alle Fahrzeug-GLBs, Lackfarben, Bremslicht und Fern-LOD im 3D-Viewport prüfen |
| Avatar-Studio | `src/editor/avatar_studio.tscn` | V2-Avatar (`AvatarConfig`) mit Teilen, Farben, Kopfbedeckung & Größe live testen |
| Innenraum-Studio | `src/editor/interior_studio.tscn` | Betretbare Gebäude & Wohnungen inkl. Tür-Markierungen inspizieren |
| Asset-Galerie | `src/editor/asset_gallery.tscn` | Ganze Modell-Ordner aus `assets/models/` im 3D-Raster durchstöbern |

## 2. Stadt & Gebäude bearbeiten (Hybrid-Workflow)

1. Öffne **`Stadt-Werkbank (3D)`** im Dock.
2. Wähle optional im Dock eine andere Karte (**Nivo / Neontal**, **Kronhöhe** oder eine eigene Karte
   aus `user://karten/`) und klicke **„Karte laden“**.
3. Mit **„Tag / Nacht“** schaltest du im Editor zwischen dem echten Nacht-Look und hellem
   Arbeitslicht um (hat keinen Einfluss auf das laufende Spiel).
4. **Gebäude oder Props platzieren:**
   - Kategorie und Modell im Dock wählen → **„+ Gebäude vor Kamera setzen“** (oder Prop-Typ + Text
     → **„+ Prop vor Kamera setzen“**).
   - Der neue Node (`EditorBuildingNode` / `EditorPropNode`) erscheint unter `ManualLayer` im
     Scene-Tree und lässt sich mit den normalen Godot-Gizmos (`W` verschieben, `E` drehen,
     `Cmd/Strg+D` duplizieren, `Entf` löschen) bearbeiten.
   - Auch der `SpielerStart`-Marker unter `ManualLayer` kann frei verschoben und gedreht werden.
5. **Änderungen ins Spiel übernehmen:**
   - Klicke **„In Karte speichern“** im Dock.
   - Die Änderungen werden über `MapValidator` geprüft, sauber in `karte.json` geschrieben und
     sofort in der Vorschau (sowie beim nächsten Spielstart und im In-Game-Baumodus) sichtbar.

> **Hinweis:** Prozedurale Straßen- und Gebäudemeshes sind im Editor bewusst nicht als
> Szenen-Eigentum (`owner`) markiert, damit `.tscn`-Dateien klein und Git-freundlich bleiben.

## 3. Look, Himmel, Licht & Spielparameter tweaken

- **`resources/config/night_look_default.tres`** (`NightLookConfig`): Himmel, Horizont-Glow,
  Wolken, Mond, Umgebungslicht, Bloom/Glow, Tonemapping und Nebel. Änderungen im Inspector
  aktualisieren den 3D-Viewport sofort live und wirken auch im laufenden Spiel.
- **`resources/config/city_config_default.tres`** (`CityConfig`): Straßenmaße, Laternenabstand,
  max. Bürger und Fahrzeuge.
- **`resources/config/traffic_timing_default.tres`**: Ampelphasen.
- **`resources/config/avatar_preview_default.tres`** (`AvatarConfig`): Vorschau-Profil für das
  Avatar-Studio.
