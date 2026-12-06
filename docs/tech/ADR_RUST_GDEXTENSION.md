# ADR: Compute-heavy world logic in Rust (GDExtension)

Status: accepted, in use.

## Context

- The game uses Godot 4.7 with about 49,000 lines of statically typed GDScript.
- Structure is already enforced by `gdlintrc`: at most 300 lines per file, 40 per function, a
  header comment in every file.
- Some operations in the build mode and in interiors are pure CPU geometry: polygon clipping, grids
  and graphs in loops. GDScript is roughly 10 to 50 times slower than compiled code at exactly that.

Measured bottlenecks before the change:

| Operation | Before | Target | Code |
|---|---|---|---|
| Final state after a street change | 120–630 ms | < 50 ms | `src/world/streets/` (clip, junctions, mesher) |
| Filling a block (build mode) | 250–950 ms, cold up to 3.4 s | < 100 ms | `src/world/city/building_filler.gd`, `footprint_grid.gd` |
| Building one floor (interiors) | 60–106 ms | ≤ 50 ms | mesh slicing and trimesh in `src/world/interiors/` |
| Rebuilding the lane network | ≈ 440 ms | < 100 ms | `src/world/traffic/lanes/` |
| GPU (shadows, post-processing) | 10–19 ms | – | Rust does **not** help here |

## Decision

Geometry kernels move step by step into a Rust GDExtension based on `godot-rust/gdext`. Everything
else stays in GDScript: scenes, UI, game logic and network protocol.

1. The interface stays narrow: Rust takes `PackedVector2Array`/`PackedFloat32Array` and returns
   finished mesh arrays. GDScript calls it through a class that keeps its existing API.
2. The GDScript version stays as a fallback. A test checks that both versions return identical
   results.
3. A kernel is only moved if it gets at least 5 times faster.

**Exception for networking:** remote access without port forwarding uses iroh, which only exists in
Rust. The protocol logic (messages, `game_message.gd` etc.) stays in GDScript; only the transport
(`IrohLink`, `IrohServer`) comes from Rust. See `docs/multiplayer/REMOTE_ACCESS.md`.

## Results

| Kernel | GDScript | Rust | Measured with |
|---|---|---|---|
| Street rebuild, worst 64 m window | 140 ms | 18 ms | `b3_probe` |
| of which clipping (`StreetClip`) | ≈ 60 ms | < 1 ms | `b3_probe` |
| of which heights of junction clusters | 20–32 ms | ≈ 3 ms | `b3_probe` |
| Lane network, junction search `JunctionGate` (whole map) | 210 ms | 21 ms | probe via `LaneNet` |
| Building a floor in the `mt_wohn` tower | 14–18 ms | 5–12 ms | probe via `InteriorModel.floor_data` |

All kernels are bit-identical to their GDScript versions, each checked by a test.

Some bottlenecks were not about the language but about linear searches. An index helped more than
any port there, with identical results:

| Place | Before | After | Change |
|---|---|---|---|
| Filling a block in a full city (2,865 footprints) | 741 ms | 21 ms | `FootprintGrid` instead of a list in `BuildingFiller` |
| Gates in industrial fences | 99 ms | 8 ms | `FootprintGrid` in `IndustryFence.plan_gates` |
| First build of junction data | 162 ms | 98 ms | edge index `StreetJunction.incidence` |

City planning (`plan_all`) takes about 2 s in total; the rest is Godot's polygon operations and
model loading. GPU load (draw calls, shadows, characters) is not a language question.

## Consequences

- **Plus:** build mode stutters are gone, and code can be shared with the Rust services (e.g. the
  remote access wire protocol).
- **Minus:** a native library must be built per platform (macOS arm64/x86, Windows, Linux). CI
  takes longer, and `tools/check.sh` runs `cargo build` first.
- **Not affected:** GPU load, draw calls and skeletal animation. Those need instancing, LOD and
  shader work, not another language.
