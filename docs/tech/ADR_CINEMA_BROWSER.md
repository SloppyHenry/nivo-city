# ADR: Browser for the cinema screen

Status: proposed. macOS (Apple M1) works. On Linux the extension is not usable so far: the game hangs on a real desktop and loses the video after about 30 s on a virtual display. Windows and Steam Deck are not yet run.

## Decision so far

Use [Godot CEF](https://github.com/dsh0416/godot-cef) 2.2.1 (MIT, Rust, Chromium 156) with the official YouTube IFrame player. The game serves the player page on `127.0.0.1`, which gives the player a normal web origin. The server only ever sends video id, position and state.

## Measured on macOS, Godot 4.8

| Question | Result |
|---|---|
| Picture and sound | Work at 1280x720 (`hd720`). Sound is captured and played by an `AudioStreamPlayer3D` at the screen. |
| GPU path | Broken. Default settings fail with "Metal snapshot requires a tracked texture"; with `GODOT_MTL_SYNC_MODE=none` the picture freezes after the start. |
| CPU path | Works. Use `enable_accelerated_osr = false` on macOS. |
| Load of the game process | About 9 % CPU without and 37 to 49 % with the browser in the test room, plus helper processes. |
| Memory | Helper processes about 0.7 GB resident in sum (shared pages counted more than once). |
| Frame time | 16.7 ms on average and at p99 over 150 s in the bare test room with vsync at 60 Hz. The cost inside the full game is not measured. |
| Long run | 150 s without an interruption. |
| Sync of two games | Within about 0.1 s once settled, measured on the audible sound; a few seconds off while joining, up to about 0.5 s in the window around a seek. |
| Crash of GPU or page process | The game keeps running. After a page crash it gets `render_process_terminated`. |
| Crash inside the game process | Not covered. Chromium's main part runs in the game process. |

## Measured on Linux x86_64 (NVIDIA, virtual display without desktop, dummy audio)

| Question | Result |
|---|---|
| Start | The page only loads with the switch `password-store=basic`. Without it nothing loads and no error is reported. |
| CPU path | Picture and sound work, but in every run the player stops after about 25 to 35 s with error 5. Loading the video again does not help. |
| Requests | All video requests are answered with status 200, so the allow list is not the cause. The cause is unknown; YouTube may not accept this environment as a normal viewer. |
| GPU path | The video plays, but the screen stays empty: the virtual display has no DRI3. |
| First import | The first headless import of the test project aborted with a core dump. It matters for CI and needs its own check. |

## Measured on a Linux desktop (KDE, Wayland session, NVIDIA)

Two runs of two minutes, GPU and CPU path. Both hung while Chromium was being initialised, before any page was created. Chromium is initialised on the main thread of the game, so the whole game froze. The cause is unknown.

## Proposal: browser in its own program

Not built yet. A small helper program in Rust runs Chromium and hands finished pictures and sound to the game through shared memory. The game starts it when a player enters a hall and stops it afterwards.

- A hang or crash of the browser no longer stops the game.
- The game loads no foreign extension, so there is no Vulkan hook, no import crash and no rule that it must be present at start.
- The helper sets its own switches, so the Chromium sandbox and a block for local files become possible. This has to be proven per platform.
- The helper can be an optional download.
- Cost: more own code, and pictures always go through main memory. On macOS that is already the only working path.

## Compressed size per platform

Linux x86_64 190 MB, Windows x86_64 186 MB, macOS universal 309 MB (two architectures).

## Constraints

- The prebuilt Chromium has VP9, AV1 and Opus but no H.264 or AAC.
- The extension always passes `no-sandbox`.
- The request filter, used as an allow list, blocks foreign web pages (tested), but not `file://` addresses set by the game itself (tested). The game must never pass on an address, only a checked video id.
- The extension must be loaded at game start. Chromium itself starts with the first screen and stays until the game ends.
- The macOS bundle is signed ad hoc; signing and export with the game are untested.
