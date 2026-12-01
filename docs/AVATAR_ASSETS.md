# Blender-Assets des Avatar-Editors

Der Editor baut Avatare aus den Testbögen des Blender-Projekts
`../blender-pipeline` (Quelle `src/neonpixel-menschen.py`,
Hintergrund `KONZEPT_MENSCHEN.md`, Übersicht `README.md`). Die GLBs werden **nie von Hand
bearbeitet**, sondern im Skript geändert und neu gebaut.

## 1. Bestand (`assets/teile/`)

| Datei | Anzahl | Inhalt | Slot im Editor |
|---|---|---|---|
| `monitor_<typ>.glb` | 10 | ein Gehäusetyp je Figur (crt, flach, rund, handy, tv, laptop, tablet, konsole, terminal, uhr) | Kopf |
| `haar_<nr>_<frisur>_<bedeckung>.glb` | 25 | Testbogen `haar_test`: 15 Frisuren plus Kopfbedeckungen | Haare |
| `kleid_00…06_<name>.glb` | 7 | Oberteile (tshirt … bauchfrei) | Oberteil |
| `kleid_07…13_<name>.glb` | 7 | Unterteile (hose … kleid) | Hose |
| `kleid_14…18_<name>.glb` | 5 | Jacken (bomber … mantel) | Jacke |
| `kleid_19…22_<schuh>_shorts.glb` | 4 | Schuhe (hightop, stiefel, sandalen, plateau); Sneaker stammt aus `kleid_00_tshirt` | Schuhe |
| `zub_<nr>_<name>.glb` | 14 | Zubehör und Hilfsmittel; je vier Figuren teilen denselben Körper | Accessoires |
| `figur_00.glb` | 1 | Spender der 30 Animationsclips | Animation |

`kleid_00_tshirt` ist das **Grundskelett**: Alle Teile werden auf dessen Skin-Bind-Posen
umgebunden. Dazu `assets/gesicht/` (Ausdrucks-Atlas 96 × 48 px und Shader, Import mit Filter
*Nearest*, ohne Mipmaps) und `assets/namen.json` (Anzeigenamen).

## 2. Namenskonventionen

- Dateien: `<bogen>_<laufnummer>_<variante>[_<zusatz>].glb`, alles klein, Umlaute als ae/oe/ue.
- Jede Figur hat **ein** Mesh, dessen Name auf `_koerper` endet, unter `Skeleton3D`.
- Materialien heißen `vx_<rrggbb>` (Voxelfarbe), `vx_neon_<rrggbb>` (Leuchtfarbe) und
  `bildschirm_<rrggbb>` (Monitorgesicht).
- Die Wurzel trägt Extras (glTF `extras`). Wichtig für den Editor ist `lichtrollen`:
  JSON *Materialname → Rolle* (haut, haut_schatten, haar, haar_ansatz, oberteil, unterteil, jacke,
  schuhe, sohle, kopfbedeckung, gehaeuse, gehaeuse_rahmen, bildschirm_rand, aufkleber, metall,
  neon, armband …). Der Editor schneidet Teile über diese Rollen aus und färbt sie über
  `NeonPalette` neu.
- Achtung: Rollen hängen an der **Farbe**. Haben zwei Kleidungsstücke im Testbogen dieselbe
  Farbe, teilen sie die Rolle (Beispiel: Leggings tragen die Schuhfarbe, Stoppeln haben gar keine
  Rolle). Der Katalog fängt das mit `bone_roles`/`rename` bzw. mit der Differenz zur Glatze ab.

## 3. Rig und Bones

- 19 Bones mit Godot-Humanoid-Namen: Hips, Spine, Chest, Neck, Head, Left/Right Shoulder,
  UpperArm, LowerArm, Hand, UpperLeg, LowerLeg, Foot.
- **Starres Skinning**: jeder Voxel gehört mit Gewicht 1 zu genau einem Bone. Darum reicht
  beim Umbinden `v' = bind_basis⁻¹ · bind_spender · v` (`src/build/part_extractor.gd`).
- Blickrichtung: Blender −Y = Godot **+Z**; die linke Körperseite liegt bei +X.
  1 Einheit = 1 m, Ursprung am Boden. Voxelgröße 2,5 cm.
- Achsen der Clips: Gliedmaßen X− = nach vorn, Rumpf X+ = nach vorn beugen. Der
  `LookModifier` legt seine Drehungen danach auf Chest, Neck und Head.
- Clips (30, NLA-Spuren → glTF-Animationen, Schleifen enden auf `-loop`): u. a. stehen,
  umschauen, warten, strecken, nicken, jubeln, springen, winken. Der Editor übernimmt nur
  Rotationsspuren, damit sich verschieden große Körper nicht verschieben.

## 4. glTF-Exporteinstellungen

Gebaut wird mit `blender-pipeline/bp bauen neonpixel-menschen <variante>`. Die Pipeline ruft
`bpy.ops.export_scene.gltf` mit diesen Werten auf (`projekt.json` und `bpipe/ausgabe.py`):

| Einstellung | Wert |
|---|---|
| `export_format` | `GLB` |
| `use_selection` | `True` (je Wurzelobjekt eine Datei in `export/einzeln/`) |
| `export_yup` | `True` |
| `export_apply` | `False` (Modifikatoren nicht anwenden) |
| `export_extras` | `True` (nötig für `lichtrollen`, `bildschirm_json` …) |
| `export_skins` | `True` |
| `export_animation_mode` | `NLA_TRACKS` |
| `export_merge_animation` | `NLA_TRACK` |

Einheit ist Meter (glTF kennt keinen Exportmaßstab).

## 5. Neues Teil hinzufügen

1. Option im Blender-Skript ergänzen (z. B. in der Kleidungs- oder Frisurenliste) und dabei
   über `k.rolle(farbe, "<rolle>")` eine **eigene Lichtrolle** vergeben. Eine Farbe, die schon
   eine andere Rolle trägt, vermeiden.
2. Passenden Testbogen bauen (`kleid_test`, `haar_test`, `zubehoer_test`, `monitor_test`).
3. Die neue GLB aus `export/einzeln/` nach `sandbox/avatar_editor/assets/teile/` kopieren und
   dem Schema aus Abschnitt 2 folgend benennen. GLBs laufen über git LFS.
4. `godot --headless --path sandbox/avatar_editor --import` ausführen.
5. Kleidung und Haare erkennt `AvatarCatalog` am Dateipräfix automatisch (Nummernbereiche in
   `_init`). Zubehör braucht einen Eintrag in `ACCESSORIES` mit einer Vergleichsfigur, die
   denselben Körper hat.
6. Anzeigenamen in `assets/namen.json` ergänzen.
7. `godot --headless --path sandbox/avatar_editor -s res://tests/run_tests.gd` muss
   `ALLE TESTS OK` melden. Danach mit `tools/shot.gd` einen Screenshot prüfen.
