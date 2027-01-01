# Avatar assets

Players and pedestrians are put together from voxel parts made in the project's Blender pipeline
(not part of this repository). The GLB files in `assets/models/menschen/` are **never edited by
hand**; they are changed in the Blender scripts, rebuilt and synced with `tools/dev/sync_assets.py`.

Code: `src/avatar/` (`data/avatar_catalog.gd` lists the parts, `build/part_extractor.gd` cuts and
rebinds them, `build/avatar_colors.gd` recolors them).

## Files

| Files | Content | Slot |
|---|---|---|
| `monitor_<type>.glb` | Head casings (crt, flat, round, phone, tv, laptop, tablet, console, terminal, watch …) | Head |
| `kt_<casing>_haar_<style>[_unter_hut].glb`, `kt_<casing>_hut_<hat>.glb` | Head parts: hair style and headwear per casing | Hair, headwear |
| `haar_*.glb` | Hair test sheet | Hair |
| `kleid_*.glb` | Tops, bottoms, jackets, shoes | Top, trousers, jacket, shoes |
| `zub_*.glb` | Accessories and aids | Accessories |
| `figur_00.glb` | Donor of the animation clips | Animation |
| `<job>.glb` (e.g. `streifenpolizei`, `feuerwehr`, `kurier`) | Ready-made work outfits | – |
| `kleiderkatalog.json` | Style catalogue: style → parts per slot (`AvatarStyles`) | – |
| `namen.json` | Display names | – |

`kleid_00_tshirt` is the **base skeleton**: all parts are rebound to its skin bind poses. Monitor
faces use expression atlases (`*_monitor_atlas_<color>.png`, imported with the *Nearest* filter and
without mipmaps).

## Naming conventions

- File names are lower case, umlauts written as ae/oe/ue.
- Every figure has **one** mesh whose name ends in `_koerper`, under `Skeleton3D`.
- Materials are called `vx_<rrggbb>` (voxel color), `vx_neon_<rrggbb>` (glow color) and
  `bildschirm_<rrggbb>` (monitor face).
- The root carries glTF `extras`. The important one is `lichtrollen`: JSON *material name → role*
  (haut, haut_schatten, haar, oberteil, unterteil, jacke, schuhe, sohle, kopfbedeckung, gehaeuse,
  bildschirm_rand, metall, neon, armband …). The game cuts parts out by these roles and recolors
  them from `NeonPalette`.
- Roles are tied to the **color**. If two pieces in a test sheet share a color, they share a role;
  the catalogue handles that with `bone_roles`/`rename` or by diffing against the bald figure.

## Rig and bones

- 19 bones with Godot humanoid names: Hips, Spine, Chest, Neck, Head, Left/Right Shoulder,
  UpperArm, LowerArm, Hand, UpperLeg, LowerLeg, Foot.
- **Rigid skinning**: every voxel belongs to exactly one bone with weight 1. So rebinding is just
  `v' = bind_base⁻¹ · bind_donor · v` (`part_extractor.gd`).
- Facing: Blender −Y = Godot **+Z**; the left side of the body is at +X. 1 unit = 1 m, origin on
  the ground, voxel size 2.5 cm.
- Clip axes: limbs X− = forward, torso X+ = bend forward. `LookModifier` applies its rotations to
  Chest, Neck and Head accordingly.
- Clips (NLA tracks → glTF animations, looping ones end in `-loop`): standing, looking around,
  waiting, stretching, nodding, cheering, jumping, waving and more. The game only uses rotation
  tracks so bodies of different sizes do not shift.

## glTF export settings

| Setting | Value |
|---|---|
| `export_format` | `GLB` |
| `use_selection` | `True` (one file per root object) |
| `export_yup` | `True` |
| `export_apply` | `False` (do not apply modifiers) |
| `export_extras` | `True` (needed for `lichtrollen` etc.) |
| `export_skins` | `True` |
| `export_animation_mode` | `NLA_TRACKS` |
| `export_merge_animation` | `NLA_TRACK` |

The unit is meters (glTF has no export scale).

## Adding a part

1. Add the option in the Blender script and give it its **own light role**; avoid a color that
   already carries another role.
2. Build the matching test sheet and sync the new GLB with `tools/dev/sync_assets.py`, following
   the naming scheme above. GLBs are stored in Git LFS.
3. Run `godot --headless --path . --import`.
4. Clothes and hair are picked up by `AvatarCatalog` from the file prefix. Accessories need an
   entry with a comparison figure that has the same body.
5. Add display names to `namen.json`.
6. `./tools/check.sh` must pass (`tests/unit/test_avatar.gd`).

## Monitor heads of the V2 figures

`assets/models/nivopixelv2/koepfe/kopf_*.glb` have no modeled face. `monitor_gesicht.gdshader`
draws a cell of `menschen/monitor_atlas_maske.png` directly on their `bildschirm` surface:

- UV 0..1 is the centered face area (4:3, upright, (0, 0) top left); everything outside is only glass.
- `V2Materials.apply_head*` puts the shared screen material on the head. All per-figure values
  (cell, colors, blinking, glitch, screen on/off) are instance parameters.
- The player avatar is driven by `MonitorFace` (blinking, talking, short expressions). Pedestrians
  have no driving node: `V2CitizenBody.show_face(cell, blink)` sets the cell once and the shader blinks.
- `MonitorFrightCells` adds a fifth atlas row with four frightened faces (`angst_1` to `angst_4`) when
  the material is made; the atlas file stays as delivered.
- The surface `neon` only holds status LEDs and home buttons (crt, tablet, terminal).
- Check picture: `tools/dev/bilder/gesichter_shot.gd`.

## Swimming clips of the 3D figures

`assets/models/nivopixelv2/clips/schwimmclips.glb` holds seven clips on the base body: `Swim_Crawl`,
`Swim_Tread`, `Dive_Swim` and `Wade_Walk` loop, `Dive_Down`, `Dive_Up` and `Climb_Out` play once.
`SwimClips` copies them into the library of every body and rewrites the track paths, because each
body has its own armature name. `SwimMotion` picks the clip from posture, speed and depth. The root
bone never moves; the game moves the figure, and the water surface lies 0.95 m above the origin.
`clips/tauchclips.glb` adds `Scooter_Dive`, `Scooter_Surface`, `Scooter_Idle` and `Lamp_Dive` (all loop).
`clips/sturzclips.glb` adds the fall into the water: `Fall_Flail` (loop, feet first) and `Fall_Header`
(once, holds its last picture).
`clips/schwimmstile.glb` adds the strokes at the surface, all loops: `Swim_Breast`, `Crawl_Calm`,
`Crawl_Sport` and `Swim_Fins`. `SwimClips.STROKES` tells when hands and feet hit the water.

## Swimwear and diving gear of the 3D figures

Swimwear and wetsuits are ordinary bodies (`koerper/koerper_bade_*`, `bikini_*`, `badeanzug_*`,
`neopren_*`, `uv_shirt`). The diving gear in `tauchen/` is worn as accessories and put on by `DiveGear`:

- `maske_<head>` and `schnorchel_<head>` hang on the head holder without offset. A mask replaces
  the headwear; with a tank the snorkel gives way to the regulator.
- `tauchflasche`, `atemregler_<head>` and `flossen` are skinned meshes moved onto the figure's
  skeleton. The tank replaces accessories on the back, fins hide the `Schuh_*` meshes.
- `tauchlampe` and `unterwasser_scooter` follow `Fist.R` as described in `tauchen/befestigung.json`.
  Node `lichtpunkt` carries the beam (-Z forward), `scooter_propeller` turns around its own Z axis.
- Fins, lamp and scooter only show while swimming and on the editor stage. The scooter also
  raises the swimming speed (`SCOOTER_SPEED` in `water/swim.rs`); the server allows it only to
  players who wear one.
