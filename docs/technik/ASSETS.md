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

**Keine** fertigen 3D-Modelle von außen (auch keine Voxel-Packs, Entscheidung 2026-11-15). Neue 3D-Elemente entwerfen wir selbst (prozedural oder eigene `.vox`). Die Recherche zu CC0-Voxel-Packs liegt nur als Archiv in `docs/pakete/brief_assets_3d.md`.

**Neu (Entscheidung 2026-11-16): eigene Blender-Modelle.** Die Voxel-Modelle aus der eigenen Blender-Pipeline (`../blender-pipeline`, Lizenz: eigene Assets) dürfen die prozeduralen Platzhalter ersetzen. Sie liegen als GLB (Git LFS) in `assets/models/<gruppe>/`, kommen nur über `tools/dev/sync_assets.py` ins Projekt und werden nie von Hand geändert. Fremde 3D-Modelle bleiben ausgeschlossen. Einbau: `docs/AUFTRAG_ASSETS.en.md`.

## Beschaffung

```bash
./tools/fetch_fonts.sh
```

Lädt die TTF-Dateien samt `OFL.txt` nach `assets/fonts/`. Kenney-Sounds lädt das Team von Hand (ZIP von kenney.nl) und legt die benötigten `.ogg` nach `assets/audio/sfx/`.

## Pflicht

- Jede Fremddatei wird in `assets/CREDITS.md` mit Name, Autor, Lizenz und URL eingetragen.
- Fehlt eine Schrift, nutzt der Code die Godot-Standardschrift weiter (kein Absturz).
