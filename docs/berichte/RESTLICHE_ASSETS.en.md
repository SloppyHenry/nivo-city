# Remaining Blender assets: import report

Branch `claude/restliche-assets-29cc67`. Source: `/Users/henryroth/Projekte/Blender/assets/*/export/einzeln/`.
All GLBs were copied with `tools/dev/sync_assets.py --add` (manifest + sha256, Git LFS);
no GLB was edited.

## Imported (264 GLBs)

| Package | Group | GLBs | How the game uses it |
|---|---|---|---|
| cologne-wahrzeichen (churches) | `koeln_kirchen` | 10 | new city file `resources/staedte/koeln.json`, tab "Kirchen" |
| cologne-wahrzeichen (rest) | `koeln_wahrzeichen` | 21 | `koeln.json`, tab "Wahrzeichen" |
| bonn-wahrzeichen2 | `bonn_wahrzeichen2` | 13 | `bonn.json`, tab "Wahrzeichen" |
| bonn-wahrzeichen-p2 | `bonn_wahrzeichen_p2` | 39 | `bonn.json`, tab "Wahrzeichen" |
| bonn-wahrzeichen (missing ones) | `bonn_wahrzeichen` | 10 | existing Bonn tab |
| bonn-kirchen (missing ones) | `bonn_kirchen` | 12 | existing Bonn tab |
| neonpixel-haeuser (missing ones) | `haeuser` | 26 | building catalog, tab "WEITERE" |
| villen, chinatown, koreatown, little-italy, laeden, aemter, campus, vergnuegen, unterwelt, freizeit (+bowlingcenter), arbeit, weltwahrzeichen, hafen, bruecke | same-named groups (`little_italy`) | 77 | building catalog, tab "WEITERE" (no city area lists them yet) |
| neonpixel-wahrzeichen | `wahrzeichen` | 1 (`broadway_bruecke`) | building catalog |
| baeume, blumen, buesche, gras, park (missing ones) | same groups | 25 | decoration groups: greenery catalog picks up whole groups |
| neonpixel-strassen | `strasse` | 10 | decoration group `strasse` |

Buildings are only placed by the player in the building editor, so the default
city, its draw calls and fps are unchanged. The new groups were added to
`PACKAGE_GROUPS` in `sync_assets.py` so `--add` works without `--group`
(Cologne churches still need `--group koeln_kirchen`).

## Skipped, and why

| Package | Reason |
|---|---|
| neonpixel-tiere (50), neonpixel-fische (24) | the game has no animal/fish system; inventing one is out of scope |
| neonpixel-fahrzeuge, -fahrzeughandel, -tuning, -zweiraeder, -hubschrauber | vehicle code is being changed on `feat/blender-autos`; not touched here |
| neonpixel-menschen (189 missing) | the avatar catalog lists its parts explicitly; the missing parts need avatar-editor design decisions |
| bonn-bausatz (133), neonpixel-akw-intakt/-ruine, neonpixel-baustelle, neonpixel-bowlingbahn | kits of parts without an assembly logic in the game |
| neonpixel-hochbahn | needs a track system (like roads); none exists |
| neonpixel-kleinkram, -requisiten, -neonschilder, -spielgeraete, -zaeune | props/signs with no placement logic; `zaeune` maps to `garten`, which is not a decor group and would flood the building catalog |
| hogwarts | not exported to `export/einzeln/`; not a Nivo City asset |

Category mapping for the new home groups is in `BuildingCatalog.CATEGORY_OF_GROUP`
(home catalog now 249 keys, was 142).

## Checks

- `./tools/check.sh`: green (961 tests). Note: the Rust test `fern::tests::gast_und_gastgeber`
  failed once and passed on rerun (network timing, unrelated).
- `perf_driver.gd raw pop:160:60`: 60.0 fps, 865 draw calls. The default city is unchanged;
  new models only appear when placed in the building editor.
- Screenshots: `docs/screenshots/restliche_assets/` (script `tools/dev/bilder/restliche_assets_shot.gd`,
  uses the game's flattened near mesh). Triangles (near mesh): most buildings 2k–60k.

## Open points

- **Kölner Dom is 1.7 M triangles** (near mesh). One placed Dom dropped the shot run to ~16 fps.
  It needs a lighter export in Blender (or a decimated LOD) before it is used in a city;
  `bonn_wahrzeichen_p2` has a 3 M-triangle budget in its `projekt.json`, so check heavy ones too.
- The new neonpixel groups sit in "WEITERE"; assigning them to city areas
  (`CityModelLists`) is a design decision.
- Worktree pitfall: if Godot imports before `git lfs pull`, it rewrites tracked `.import`
  files with `valid=false`; restore them with git and reimport.
