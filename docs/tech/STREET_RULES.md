# Street rules

The street network follows the model of city builders like Cities: Skylines. Plan
(`street_plan.json`) → graph (`StreetGraph`) → **normalization** (`StreetNormalizer`) → **junction
model** (`StreetNodeShape`, `StreetCluster`) → meshes (`StreetMesher`, `StreetMarkings`,
`StreetPlazas`). All parameters live in `src/world/streets/rules/street_rules.gd` (`StreetRules`);
the rule check (`StreetChecker`) reads the same values.

## Checking

```bash
godot --headless --path . -s tools/dev/karten/street_rules_check.gd
godot --headless --path . -s tools/dev/karten/street_rules_check.gd -- crop:<x>:<z>:<half width m> [clean]
```

Writes `.tmp/shots/street_rules.png` (2 px = 1 m; node types in color, violations as rings; `clean`
without rings and nodes) and `street_rules.txt` (count per rule, violations with coordinates, key
figures). The tool uses the **technical check** (`StreetChecker.check_technical`, all rules in the
table below).

**Smoothness** of the drawn surfaces: `street_smooth.gd` prints the largest kink of the curb lines,
the sidewalk width against its nominal width and the seams (`StreetSmoothCheck`), with pictures;
`street_obstacles.gd` counts houses, furniture, lanes and walkways that do not fit the surfaces.
`tests/unit/test_street_smooth.gd` holds the limits.

```bash
godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/karten/street_smooth.gd tag:now crop:0:22:80
godot --headless --path . --script tools/dev/start.gd -- res://tools/dev/karten/street_obstacles.gd
```

**Editor check** (`StreetChecker.check_built` → `StreetNetCheck`): the network is built by hand, so
the street editor only reports what matters for the city:

| Check ID | Parameter | Meaning |
|---|---|---|
| `nicht_angebunden` | – | The street is outside the largest connected network. |
| `fast_angebunden` | `NEAR_LOOSE` 8 m | A loose end right next to a street but not connected (plaza edges, gates and turning circles excluded). |
| `bauplatz` | `MIN_LOT_DEPTH` 12 m | Less space between the sidewalk edges of two (nearly) parallel streets; negative = overlap (counts at any angle). Sharp wedges at junctions do not count. |
| `triangulation` | – | A junction surface could not be built (hole in the game). |

`tests/unit/test_street_rules.gd` enforces 0 findings in the **generated** plan (without
overrides); hand-made changes show their findings in the editor.

## Rules

| Rule (check ID) | Parameter (`StreetRules`) | Value | Reason |
|---|---|---|---|
| Corner radii (curb) | `CORNER_RADIUS` per class, pair = minimum; `MAX_TANGENT`; `MIN_CORNER_RADIUS` | 10/10/7/5/4/3/0 m; 8 m; 0.6 m | The minor street defines the corner; sharp corners get a smaller radius (r = T·tan(α/2)) instead of spikes. |
| Minimum angle between arms (`arm_angle`) | `MIN_ARM_ANGLE_DEG` | 20° | Sharper arms create wedges without a roadway; the Broadway (27°) stays allowed. |
| Width transition (`taper`) | `TAPER_RATIO`, `TAPER_MIN` | 5 m per m of half width, ≥ 6 m | Roadway and sidewalk narrow at an angle instead of a step. The transition lies entirely on the **narrower** street; the wide one ends at the node, so it does not collide with a nearby junction. |
| Minimum node / ribbon distance (`stub`) | `MIN_RIBBON`, `MIN_STUB` | 3 m, 6 m | Shorter edges merge into the junction cluster; stubs < 6 m are dropped. |
| Snapping near ends | `NEAR_END_SNAP`, `NEAR_LOOSE` | 6 m; edge + 8 m | An end right next to another edge becomes a T node or is moved onto an existing node. An end that stops just short of a street (up to the sidewalk edge + 8 m) is extended to it. Ends further away stay loose and are reported. |
| Kink (corner node) | `KNICK_MIN_DEG` | 25° | A change of direction from 25° (also two streets forming an L) becomes a node with a junction shape: sharp corner outside, curb radius inside. Smaller kinks are rounded into a curve. |
| Star node → plaza | plazas `bw` in the template | Ellipse 44 × 19 m per 98 m of Broadway | Where a diagonal axis meets the grid next to a grid junction, no multi-way node is created: a plaza ellipse encloses both crossings and the grid nodes, side streets end at its edge, the main street runs through. Leftover areas inside are paving; zebra crossings only appear at real junctions of the approaches. |
| Bend node (`bend_node`) | – | degree 2, same class | Resolved into a polyline (except kinks). |
| Curves (`curve_radius`) | `MIN_CURVE_RADIUS` per class, `BEZIER_K`, `ROUND_MAX_SHARE`, `ROUND_MIN_DEG`, `CURVE_TOLERANCE` | 10/10/12/8/8/8/4 m; 1.5; 0.5; 1°; 0.85 | Kinks are rounded with a quadratic Bézier (apex radius ≈ 0.7·R, hence the factor 1.5), at most half the segment length. Douglas-Peucker (0.03 m) turns straight lines into long segments. |
| Straight approaches (`lead_in`) | `LEAD_BLEND`, `BLEND_LEN`, `BLEND_STEP` | 3 m, 24 m, 1.5 m | Inside the junction setback the arm is straight, then blends into the curve with a Bézier sampled every 1.5 m. Shorter blends (10–16 m) break junction surfaces on generated outer streets. |
| Ends | `END_CLEAR` | 1.5 m | Points right at the end of an edge are dropped. |
| Node types | `NodeType`, `node_type()` | END, CUL_DE_SAC, TRANSITION, T, CROSS, Y, MULTI | Control markings and junction shape. |
| Junction shape (`triangulation`) | `MITER_LIMIT`, `ARC_STEP_DEG` | 3 half widths; 12° | One polygon per cluster with corner radii; outer corners pointed or beveled. |
| Smooth curbs at junctions (drawn surfaces) | `StreetCurbCurve`: `SOFT_CUT`, `SOFT_CUT_BARE`, `SOFT_TANGENT`, `SHARP_TANGENT`, `STEP_DEG`; `StreetNodeSwept` | 1.5 m, 0.4 m, 18 m, 10 m, 5° | From mouth to mouth the curb is one curve. The flatter the turn, the larger the radius (the 27° turn of the Broadway: 52 m instead of 10 m); almost straight runs with a width change are an S-curve. From 42° on the class radius applies, otherwise the sidewalk would reach into the corner houses. |
| Sidewalk width at junctions (drawn surfaces) | `StreetJunctionChain.walks` | nominal width of the arm | Measured at right angles to the curb. Between arms of different width each arm keeps its own up to the corner; the change follows the outer outline. |
| Curb / sidewalk | `CURB_WIDTH` | 0.3 m | The curb stone lies at the roadway edge and follows corners; the sidewalk joins it. |
| Turning circle | `CUL_RADIUS`, `CUL_SEGMENTS` | 11 m, 32 | Disc at the dead end, as in the plan. |
| Markings per node type | `CROSSING_TYPES`, `CROSSING_GAP`, `SIGNAL_CLASSES` | T, CROSS, Y, MULTI; 1 m; MAIN/BOULEVARD/COLLECTOR | Zebra crossings and stop lines only at real junctions of signalized classes, never in clusters or turning circles (`marking_off` checks that everything lies on asphalt). |
| Ribbon splitting | `MAX_RIBBON_SEG` | 20 m | Long two-point edges are split for clipping precision and heights. |
| Edge step (`edge_step`) | `MAX_EDGE_STEP` | 5 cm | Where a junction surface meets a street, the node polygon must not be wider than the street. If an arm reaches the neighbor node, its end corners must lie inside that node's polygon. |
| Shards (`shard`) | `MIN_SHARD_WIDTH`, `MIN_SHARD_AREA`; `MIN_PIECE_WIDTH`, `MIN_PIECE_AREA` | sidewalk 0.6 m / 0.5 m²; paving 3 m / 40 m² | Leftover areas that almost vanish when shrunk by half their width, or are too small. Plaza paving is opened first (`StreetPolygons.open_parts`), which removes the slivers inside blocks. |
| Mesh rules | – | – | `asphalt_overlap`, `sidewalk_overlap`, `curb_overlap`, `sidewalk_on_asphalt`, `curb_on_asphalt`, `degenerate` (area < 1e-4 m²), `facing` (all triangles face up), `plaza_overlap`. |

## Changing a rule

1. Change the value in `street_rules.gd` (only there).
2. Run `street_rules_check.gd` and look at the image and report.
3. Fix new violations or deliberately relax the rule, and update the value and reason in this
   table.
4. `./tools/check.sh` must print `ALL GREEN`.

A new rule: add its ID to `StreetReport.RULES`, check it in `StreetChecker` (graph rules) or
`StreetMeshCheck` (mesh rules), and add a row to this table.

## Junction model in short

- Every node gets a polygon from its arms: between neighboring arms there is a gap (`StreetGap`:
  rounded, sharp, chord, taper, miter or bevel). The arms end where these gaps meet (`pull`), and
  the ribbons start there.
- Short edges and overlapping nodes merge into a **cluster** (`StreetCluster`): asphalt, sidewalk
  and curb as merged polygons.
- `StreetClip.layered` clips every ribbon triangle against the cluster surfaces and all triangles
  drawn before it, so nothing overlaps, not even on the inside of tight curves.

## Highway and ramps

- `HIGHWAY` sits at the end of the enum but counts as a major street via `StreetRules.is_major()`
  (no traffic lights or zebra crossings at its nodes).
- Minimum curve radius: highway 250 m, ramp 30 m.
- Interchange as a half cloverleaf: the feeder road crosses the highway on a bridge (7 m). In two
  opposite quadrants a loop (inside, circular arc R 50 m) and a ramp (outside) branch off at one
  node (150 m before the axis), separated by ≥ 50°. Every arm has a straight run (≥ 25 m) at the
  node; the loop consists only of circular arcs (R ≥ 80 m approach, S-curve R 100 m) and merges with
  60 m of straight road at 22° exactly onto the highway axis. A full cross gets loops in all four
  quadrants.
- Heights on curves: when rounding, the curve ends are raised along the neighboring segments
  (`StreetCurves`), otherwise a height step appears.
- Subtracting areas (`StreetPolygons.subtract`) discards leftovers below `CLIP_REST` = 0.2 m² (also
  in junction surfaces).
