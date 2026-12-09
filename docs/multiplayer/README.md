# Multiplayer docs

This folder only covers the game side. The dedicated server setup and the central services have
their own repositories:

| Topic | Where |
|---|---|
| Dedicated server: Docker, TLS, backups | [nivo-city-server](https://github.com/SloppyHenry/nivo-city-server/blob/main/docs/SELF_HOSTING.md) |
| Admin service and web UI | [nivo-city-server](https://github.com/SloppyHenry/nivo-city-server/blob/main/docs/ADMIN_SERVICE.md) |
| Central accounts | [nivo-city-coordinator](https://github.com/SloppyHenry/nivo-city-coordinator/blob/main/docs/ACCOUNTS.md) |
| Server list and invite codes | [nivo-city-coordinator](https://github.com/SloppyHenry/nivo-city-coordinator/blob/main/docs/SERVER_LIST.md) |
| Remote access without port forwarding (game side) | [REMOTE_ACCESS.md](REMOTE_ACCESS.md) |
| Server rules and settings | [SERVER_RULES.md](SERVER_RULES.md) |
| Traffic and pedestrians in multiplayer | [TRAFFIC_SYNC.md](TRAFFIC_SYNC.md) |

The game server is the game itself, exported headless: `tools/server/` (export, Docker runs) and
`deploy/` (image).

## Release checklist: native library

Server logic for life, phones, apps and messages lives in `native/rust`. Before every server
release or deploy: run `tools/native_build.sh --check`, export with `tools/server/export.sh` so
the new library is inside, and update the admin service from the matching version. A stale
library starts fine but refuses the new requests.
