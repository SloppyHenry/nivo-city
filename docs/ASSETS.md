# Asset-Entscheidung

## Entscheidung: fast alles prozedural im Code, nur Schriften (und später Sounds) von außen

| Bereich | Quelle | Begründung |
|---|---|---|
| Gebäude, Straßen, Markierungen, Laternen, Ampeln | **prozedural** (Voxel-Boxen → `ArrayMesh` / `MultiMesh`) | Einheitlicher Pixel-Look, beliebig viele Varianten, keine Lizenzfragen, kein Blender nötig |
| Fensterraster & Neon-Schilder | **prozedural** (`Image` zur Laufzeit erzeugt, Filter `nearest`) bzw. `Label3D` mit Pixel-Schrift | Pixelgenaue, leuchtende Fenster ohne Texturdateien |
| Bürger:innen & Hunde | **prozedural** aus `CitizenProfile` / `DogProfile` (Voxel-Bauteile) | Größe, Statur, Hautton, Frisur, Kleidung frei kombinierbar; Vielfalt per Datenmodell |
| Autos (Phase 8) | **prozedural** (Voxel) | Gleicher Stil wie die Stadt |
| UI-Schriften | **Google Fonts, SIL OFL 1.1**: *Press Start 2P* (Überschriften), *Silkscreen* (Fließtext) | Frei nutzbar, auch kommerziell; Lizenzdatei liegt bei |
| UI-Sounds (Phase 1 optional) | **Kenney „UI Audio“**, CC0, https://kenney.nl/assets/ui-audio | Public Domain |
| Atmo / Musik (später) | **Kenney „Sci-fi Sounds“** (CC0) bzw. eigene Synthwave-Loops | Public Domain |

**Keine** Low-Poly-Packs (Kenney City Kit, KayKit & Co.): Stilmix. **Erlaubt seit 2026-11-15:** CC0-**Voxel**-Modelle (MagicaVoxel `.vox`), die über `VoxReader` in `VoxelModel` geladen und auf `NeonPalette` umgefärbt werden. Quellen und Aufträge: `docs/pakete/brief_assets_3d.md`.

## Beschaffung

```bash
./tools/fetch_fonts.sh
```

Lädt die TTF-Dateien samt `OFL.txt` nach `assets/fonts/`. Kenney-Sounds lädt das Team von Hand (ZIP von kenney.nl) und legt die benötigten `.ogg` nach `assets/audio/sfx/`.

## Pflicht

- Jede Fremddatei wird in `assets/CREDITS.md` mit Name, Autor, Lizenz und URL eingetragen.
- Fehlt eine Schrift, nutzt der Code die Godot-Standardschrift weiter (kein Absturz).
