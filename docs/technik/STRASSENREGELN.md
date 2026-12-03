# Straßenregeln (Regelwerk des Straßennetzes)

Vorbild: Cities: Skylines. Plan (`street_plan.json`) → Graph (`StreetGraph`) →
**Normalisierung** (`StreetNormalizer`) → **Kreuzungsmodell** (`StreetNodeShape`,
`StreetCluster`) → Meshes (`StreetMesher`, `StreetMarkings`, `StreetPlazas`).
Alle Parameter stehen zentral in `src/world/streets/rules/street_rules.gd`
(`StreetRules`); die Regelprüfung (`StreetChecker`) liest dieselben Werte.

## Prüfen

```bash
godot --headless --path . -s tools/dev/karten/street_rules_check.gd
godot --headless --path . -s tools/dev/karten/street_rules_check.gd -- crop:<x>:<z>:<halbe Breite m> [clean]
```

Schreibt `.gyro_tmp/shots/street_rules.png` (2 px = 1 m; Knotentypen farbig,
Verstöße als Ringe; `clean` ohne Ringe/Knoten) und `street_rules.txt` (Zähler je
Regel, Verstöße mit Koordinaten, Kennzahlen). Das Werkzeug nutzt die
**technische Feinprüfung** (`StreetChecker.check_technical`, alle Regeln der Tabelle).

**Editor-Prüfung** (seit 2026-11-21, `StreetChecker.check_built` →
`StreetNetCheck`): Das Netz wird von Hand gebaut, deshalb meldet der Straßeneditor
nur, was für die Stadt zählt:

| Prüf-ID | Parameter | Bedeutung |
|---|---|---|
| `nicht_angebunden` | – | Straße liegt außerhalb des größten zusammenhängenden Netzes. |
| `fast_angebunden` | `NEAR_LOOSE` 8 m | Loses Ende knapp neben einer Straße, aber nicht verbunden (Platzränder, Tore, Wendehämmer ausgenommen). |
| `bauplatz` | `MIN_LOT_DEPTH` 12 m | Zwischen den Gehwegkanten zweier (fast) paralleler Straßen bleibt weniger Platz; negativ = Überlappung (zählt bei jedem Winkel). Spitze Zwickel an Kreuzungen zählen nicht. |
| `triangulation` | – | Kreuzungsfläche ließ sich nicht bauen (Loch im Spiel). |

`tests/unit/test_street_rules.gd` erzwingt 0 Meldungen im **generierten** Plan
(ohne Overrides); die Handarbeit zeigt ihre Meldungen im Editor.

## Regeltabelle

| Regel (Prüf-ID) | Parameter (`StreetRules`) | Wert | Begründung |
|---|---|---|---|
| Eckradien (Bordstein) | `CORNER_RADIUS` je Klasse, Paar = Minimum; `MAX_TANGENT`; `MIN_CORNER_RADIUS` | 10/10/7/5/4/3/0 m; 8 m; 0,6 m | Nebenstraße bestimmt die Ecke; spitze Ecken bekommen kleineren Radius (r = T·tan(α/2)) statt Spitzen. |
| Mindestwinkel zwischen Armen (`arm_angle`) | `MIN_ARM_ANGLE_DEG` | 20° | Spitzere Arme erzeugen Keile ohne Fahrbahn; Plan-Broadway (27°) bleibt erlaubt. |
| Übergang bei Breitenwechsel (`taper`) | `TAPER_RATIO`, `TAPER_MIN` | 5 m je m Halbbreite, ≥ 6 m | Fahrbahn und Gehweg verengen sich schräg statt mit Stufe; der Übergang liegt ganz auf der **schmaleren** Straße, die breite endet am Knoten (wie im Straßen-Editor von Cities: Skylines; kollidiert so nicht mit einer nahen Kreuzung davor). |
| Mindestabstand Knoten / Ribbon (`stub`) | `MIN_RIBBON`, `MIN_STUB` | 3 m, 6 m | Kürzere Kanten gehen im Kreuzungsverbund auf; Stichkanten < 6 m entfallen. |
| Einrasten naher Enden | `NEAR_END_SNAP`, `NEAR_LOOSE` | 6 m; Rand + 8 m | Ende knapp neben fremder Kante wird T-Knoten bzw. auf vorhandenen Knoten gesetzt; ein Ende, das geradeaus knapp vor einer Straße aufhört (bis Gehwegrand + 8 m), wird bis zu ihr verlängert (Einrasten wie in Cities: Skylines). Weiter entfernte Enden bleiben lose (keine Verbindungsstücke mehr, Prüfung meldet sie). |
| Knick (Eckknoten) | `KNICK_MIN_DEG` | 25° | Ein Richtungswechsel ab 25° (auch zwei Straßen als L) wird ein Knoten mit Kreuzungsform: außen spitze Ecke, innen Bordsteinradius. Kleinere Knicke werden zur Kurve gerundet. |
| Entfallen 2026-11-21 | – | – | Für das von Hand gebaute Netz gestrichen: Verbinden loser Enden bis 30 m (`GraphSnap`, erzeugte beim Löschen neue Stücke), Löschen von Sackgassen < 60 m, Zusammenlegen naher Kreuzungen (< 30 m), Wegwerfen nicht angebundener Teile. |
| Sternknoten → Platz (P1) | Plätze `bw` in der Vorlage | Ellipse 44 × 19 m je 98 m Broadway | Trifft eine Schrägachse das Raster neben einer Rasterkreuzung (Broadway: 11 m), entsteht kein Mehrfachknoten: eine Platz-Ellipse schließt beide Querungen und die Rasterknoten ein, Gittergassen enden an ihrem Rand, die Hauptstraße läuft durch. Restflächen im Platz sind Pflaster; Zebras gibt es nur an echten Kreuzungen der Zufahrten, nicht im Platz. |
| Biegeknoten (`bend_node`) | – | Grad 2, gleiche Klasse | Wird zur Polylinie aufgelöst (außer Knick). |
| Kurven (`curve_radius`) | `MIN_CURVE_RADIUS` je Klasse, `BEZIER_K`, `ROUND_MAX_SHARE`, `ROUND_MIN_DEG`, `CURVE_TOLERANCE` | 10/10/12/8/8/8/4 m; 1,5; 0,5; 1°; 0,85 | Knicke werden mit quadratischem Bézier gerundet (Scheitelradius ≈ 0,7·R, daher Faktor 1,5), höchstens die halbe Segmentlänge. Douglas-Peucker (0,03 m) macht Geraden zu langen Segmenten. |
| Gerade Zuläufe (`lead_in`) | `LEAD_BLEND`, `BLEND_LEN`, `BLEND_STEP` | 3 m, 24 m, 1,5 m | Innerhalb des Kreuzungsabzugs ist der Arm gerade, danach Bézier-Einblendung in die Kurve, alle 1,5 m abgetastet (vorher grob: gezeichnete Kurven wurden zum Vieleck). Kürzere Einblendung (10–16 m) bricht Kreuzungsflächen an generierten Außenstraßen. |
| Enden | `END_CLEAR` | 1,5 m | Punkte direkt am Kantenende entfallen. |
| Knotentypen | `NodeType`, `node_type()` | END, CUL_DE_SAC, TRANSITION, T, CROSS, Y, MULTI | Steuern Markierungen und Kreuzungsform. |
| Kreuzungsform (`triangulation`) | `MITER_LIMIT`, `ARC_STEP_DEG` | 3 Halbbreiten; 12° | Ein Polygon je Verbund mit Eckradien; Außenecken gespitzt oder abgeschrägt. |
| Bordstein / Gehweg | `CURB_WIDTH` | 0,3 m | Kantstein liegt am Fahrbahnrand und folgt Ecken, Gehweg schließt an. |
| Wendehammer | `CUL_RADIUS`, `CUL_SEGMENTS` | 11 m, 32 | Scheibe am Sackgassenende laut Plan. |
| Markierungen je Knotentyp | `CROSSING_TYPES`, `CROSSING_GAP`, `SIGNAL_CLASSES` | T, CROSS, Y, MULTI; 1 m; MAIN/BOULEVARD/COLLECTOR | Zebra/Haltelinie nur an echten Kreuzungen signalisierter Klassen, nie in Verbünden oder Wendehämmern (`marking_off` prüft, dass alles auf Asphalt liegt). |
| Ribbon-Teilung | `MAX_RIBBON_SEG` | 20 m | Lange 2-Punkt-Kanten werden geteilt: Schneidpräzision, Höhen. |
| Randsprung (`edge_step`) | `MAX_EDGE_STEP` | 5 cm | Am Übergang Kreuzungsfläche → Straße darf das Knotenpolygon nicht breiter sein als die Straße; reicht ein Arm bis zum Nachbarknoten, müssen seine Endecken in dessen Polygon liegen. |
| Scherben (`shard`) | `MIN_SHARD_WIDTH`, `MIN_SHARD_AREA`; `MIN_PIECE_WIDTH`, `MIN_PIECE_AREA` | Gehweg 0,6 m / 0,5 m²; Pflaster 3 m / 40 m² | Flächenreste, die beim Schrumpfen um die halbe Breite fast ganz verschwinden oder zu klein sind. Platzpflaster wird vorher geöffnet (`StreetPolygons.open_parts`), dadurch entfallen die Sicheln in den Blöcken. |
| Mesh-Regeln | – | – | `asphalt_overlap`, `sidewalk_overlap`, `curb_overlap`, `sidewalk_on_asphalt`, `curb_on_asphalt`, `degenerate` (Fläche < 1e-4 m²), `facing` (alle Dreiecke nach oben), `plaza_overlap`. |

## So ändert man eine Regel

1. Wert in `street_rules.gd` ändern (nur dort).
2. `street_rules_check.gd` laufen lassen und Bild/Bericht ansehen.
3. Neue Verstöße beheben oder die zugehörige Regel bewusst lockern und hier
   (Spalte „Wert“, „Begründung“) nachziehen.
4. `./tools/check.sh` muss `ALLES GRÜN` melden.

Neue Regel: ID in `StreetReport.RULES` eintragen, in `StreetChecker` (Graph-Regeln)
oder `StreetMeshCheck` (Mesh-Regeln) prüfen, Zeile in dieser Tabelle ergänzen.

## Kreuzungsmodell (Kurzfassung)

* Jeder Knoten bekommt aus seinen Armen ein Polygon: zwischen benachbarten Armen
  eine Lücke (`StreetGap`: Rundung, scharf, Sehne, Taper, Gehrung oder Fase).
  Die Arme enden am Schnitt dieser Lücken (`pull`), Ribbons beginnen dort.
* Kurze Kanten und überlappende Knoten werden zu einem **Verbund**
  (`StreetCluster`): Asphalt, Gehweg und Kantstein als vereinigte Polygone.
* `StreetClip.layered` schneidet jedes Ribbon-Dreieck an den Verbundflächen und
  allen vorher gezeichneten Dreiecken ab – keine Überlappungen, auch nicht an
  der Innenseite enger Kurven.

## Autobahn und Rampen (E3 S2.8)

- `HIGHWAY` steht im Enum hinten, zählt aber über `StreetRules.is_major()` zu den Hauptstraßen (keine Ampeln oder Zebras an ihren Knoten).
- Mindestkurvenradius Autobahn 250 m, Rampe 30 m.
- Anschlussstelle als halbes Kleeblatt (deutsches Vorbild): Die Zubringerstraße überquert die Autobahn auf einer Brücke (7 m). In zwei gegenüberliegenden Quadranten zweigen an einem Knoten (150 m vor der Achse) je eine Schleife (innen, Kreisbogen R 50 m) und eine Rampe (außen) ab, getrennt um ≥ 50°. Jeder Arm hat einen geraden Vorlauf (≥ 25 m) am Knoten; die Schleife besteht nur aus Kreisbögen (R ≥ 80 m Zulauf, S-Bogen R 100 m) und fädelt mit 60 m Geraden unter 22° genau auf der Autobahnachse ein. Ein volles Kreuz bekommt Schleifen in allen vier Quadranten.
- Höhen an Bögen: Beim Abrunden werden die Bogenenden entlang der Nachbarsegmente gehoben (`StreetCurves`), sonst entsteht eine Höhentreppe.
- Abziehen von Flächen (`StreetPolygons.subtract`) verwirft Rechenreste unter `CLIP_REST` = 0,2 m² (auch in den Kreuzungsflächen).
