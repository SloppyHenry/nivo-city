# Assets

| Area | Source | Why |
|---|---|---|
| Streets, markings, lamps, traffic lights, vehicles | **procedural** (voxel boxes → `ArrayMesh` / `MultiMesh`) | Consistent pixel look, any number of variants, no license questions |
| Buildings, people, trees, plants, props | **own Blender models** (GLB in `assets/models/<group>/`, Git LFS) | Made in the project's own voxel pipeline; procedural placeholders where no model exists yet |
| Window grids and neon signs | **procedural** (`Image` generated at runtime, `nearest` filter) or `Label3D` with a pixel font | Pixel-exact glowing windows without texture files |
| UI fonts | **Google Fonts, SIL OFL 1.1**: *Press Start 2P* (headings), *Silkscreen* (body text) | Free to use, also commercially; license files included |
| Music and sounds | **generated** with `tools/gen_audio.py` | No third-party audio |

No third-party 3D models. The GLB files are never edited by hand: they are only updated through
`tools/dev/sync_assets.py`, which also records their checksums in `assets/models/manifest.json`.

## Fonts

```bash
./tools/fetch_fonts.sh
```

Downloads the TTF files and their license texts to `assets/fonts/`. If a font is missing, the game
falls back to Godot's default font.

## Rules

- Every third-party file gets an entry in `assets/CREDITS.md` with name, author, license and URL;
  sounds in `assets/audio/CREDITS.toml`. The page "Mitwirkende & Lizenzen" in the main menu and
  the settings shows both, and `tests/unit/test_licenses.gd` names sounds, fonts, logos,
  icons and menu pictures without an entry.
- After changing `native/rust/Cargo.lock` run `tools/gen_rust_licenses.py`.
