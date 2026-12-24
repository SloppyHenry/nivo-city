# ADR: Browser for the cinema screen

Status: accepted. Built and measured on macOS (Apple M1). Linux, Windows and Steam Deck are not yet
built or run.

## Decision

A small program of its own in Rust (`native/cinema_browser`, crate `cef` 156.7.0, Chromium 156) runs
the official YouTube IFrame player without a window and hands finished pictures and sound to the
game. The game starts it when a film is on in the hall the player is in and ends it afterwards
(`native/rust/src/cinema/link.rs`, `screen.rs`). The server only ever sees video id, position and
state (`docs/concepts/KINO.md`).

- A hang or crash of the browser does not stop the game: the screen shows its still picture.
- The game loads no foreign extension.
- The program is an optional package; without it the game runs as before.
- Chromium runs with its own sandbox. If a platform only works without it, it is not shipped there.
- Cost: pictures always go through main memory.

## Link between game and program

Plain pipes, no open port and no shared memory. Input: text lines (`load <id> <s>`, `play`, `pause`,
`seek`, `rate`, `quit`). Output: messages of one kind byte, length and content: picture (RGBA
1280x720), sound (stereo, 32-bit float, 48 kHz) or a report as JSON. When the input closes, the
program ends.

## Safety

- The game hands over a checked 11-character video id, never an address.
- The page comes from memory at `https://cinema.localhost/` with a content security policy.
- Only the hosts YouTube needs are reachable. The list is applied twice: to requests and to name
  resolution. The second one also stops WebSockets and plain IP addresses, which the request filter
  alone does not see.
- Leaving the page, popups, downloads, camera, microphone, dialogs and foreign command line
  switches are refused. There is no remote debugging port.
- The profile lies in a temporary folder and is deleted at the end, after a crash at the next start.

## Measured on macOS, Godot 4.8

| Question | Result |
|---|---|
| Picture, sound, pause, jump | Work at 1280x720 |
| Sandbox | All processes of Chromium run in the sandbox. Its camera service has none on macOS and would start with the first sound, so that process ends itself before it loads Chromium (`no_camera.rs`). |
| Attempts to break out | `file://`, foreign web addresses, `127.0.0.1`, WebSocket, frames, beacons, popups, camera and leaving the page were all refused |
| Two games in step | The audible sound of both is within about 0.1 s some 4 s after joining and within 0.01 s after about 15 s |
| Crash of GPU, page or main process of the program | The game keeps running; the film comes back by itself (up to three times, then the still picture stays) |
| End of the program | 0.2 s after the input closes, up to 3 s on a busy computer |
| Load of the game process | About 22 % CPU in the bare test room, plus about 50 % in the browser processes |
| Memory | About 0.7 GB resident in sum (shared pages counted more than once) |
| Size | About 330 MB unpacked for one architecture |

The cost inside the full game is not measured yet.

## Rejected: ready-made Godot extension

[Godot CEF](https://github.com/dsh0416/godot-cef) 2.2.1 runs Chromium's main part inside the game.
On macOS it worked on the CPU path only. On a Linux desktop (KDE, Wayland, NVIDIA) it hung the whole
game while Chromium started. On a virtual Linux display the video stopped after about 25 to 35 s with
error 5; the cause is unknown, and YouTube may not accept this environment as a normal viewer. The
extension always passes `no-sandbox` and has to be present when the game starts.

## Constraints

- The prebuilt Chromium has VP9, AV1 and Opus but no H.264 or AAC.
- Videos whose owner forbids embedding cannot be shown; the hall goes on with the next one.
- The macOS bundle is signed ad hoc (`tools/cinema_browser/bundle_mac.sh`). Signing for release is
  open.
- The licenses of Chromium, CEF and the Rust packages lie in the bundle under
  `Contents/Resources/licenses`.
