# Street overrides (legacy path)

Streets are built in the game's build mode ([WORLD_EDITOR.md](../concepts/WORLD_EDITOR.md)). This
page describes the override format of the legacy loading path (`StreetOverrides`,
`MapSource.enabled = false`), which a former browser-based street editor wrote.

The generated plan stays the source of the network; hand-made changes live next to it as an
**override list** and take precedence.

## Flow

```
resources/city/street_plan.json            (generated, unchanged)
resources/city/street_plan.overrides.json  (hand-made changes)
        │
        ▼  StreetPlanData.load_file()  ── applies the overrides (StreetOverrides)
StreetPlan (polylines) ──▶ StreetGraph.build() ──▶ normalizer/curves ──▶ meshes ──▶ StreetChecker
```

**Hook:** only `StreetPlanData.load_file()`. If there is a file `<plan>.overrides.json` next to the
plan, its operations are applied to `plan.roads` **before** the graph is built. All rules (snapping,
stubs, kinks, curve rounding, junction model) and the checks run unchanged over the hand-made parts
too. Test plans have no override file.

Why the plan level and not the graph level: node and edge indices change with every generation and
every normalizer step. Operations are therefore **geometric** (coordinates in meters) and survive a
regeneration as long as the street stays roughly in place.

## Format (`street_plan.overrides.json`)

```json
{
  "version": 1,
  "ops": [
    {"op": "remove", "class": "GRID", "points": [[x, z], ...]},
    {"op": "move", "from": [x, z], "to": [x, z]},
    {"op": "add", "class": "COLLECTOR", "name": "New street", "points": [[x, z], ...]}
  ]
}
```

Every operation may carry `"kind"`: `strasse` (street, default), `gleis` (rail, applies to
`plan.tracks`, no `class`) or `parkweg` (classes FOOTPATH/GRAVEL/FOREST, default FOOTPATH). More
fields:

| Field | Meaning | Used by the generator |
|---|---|---|
| `type` | Street type: `autobahn` (HIGHWAY), `stadt_einspurig` (GRID/COLLECTOR/LANE), `stadt_mehrspurig` (MAIN/BOULEVARD, 2 lanes per direction), `auffahrt` (RAMP), `einbahn` (one-way) | classes yes; the type itself is informational |
| `oneway` | `forward` = drawing direction, `backward` = against it | no, reserved |
| `tunnel`, `crossings` | Rail: tunnels, level crossings | no, reserved |
| `{"op": "roundabout", "center": [x, z], "radius": r, "class": ...}` | Roundabout as its own element | no, reserved |

The list is applied **in order** (undo = remove the last operation).

| op | Effect on the plan | Tolerance |
|---|---|---|
| `remove` | Cuts the section out of all plan streets of the class that runs parallel to and within `REMOVE_TOL` of the given polyline, exactly between its end points. The rest ends at the junctions. | 6 m, parallel ≥ 0.85 |
| `move` | All plan points within `MOVE_TOL` of `from` jump to `to`; if a street only passes through, a point is inserted there. | 3 m |
| `add` | New plan street. Points are already smoothed (curves with the minimum radius of the class). Without `y`, the height comes from `GroundHeight`. | – |

If an operation hits nothing, a warning goes to the override log.

Code: `StreetOverrides` (apply, log), `StreetOverrideGeometry` (cut, move), `StreetEditorExport`
(JSON), `StreetEditorTypes` (path kinds and street types); tests in
`tests/unit/test_street_overrides.gd`.
