# Remote access without port forwarding (game side)

Playing with friends should need **no open ports, no domain and no certificate**. Many internet
connections no longer have a public IPv4 address of their own (DS-Lite, CGNAT).

Every server has a **server ID** and a short **invite code**. Players enter the code and connect
via [iroh](https://iroh.computer) 1.6: QUIC over UDP, end-to-end encrypted with TLS 1.3 and bound
to the server's key, hole punching for direct connections, and a relay as a fallback when both
sides sit behind strict NAT (direct connections work for roughly 80–90 % of pairs). The coordinator
only resolves codes and exchanges addresses; game traffic never goes through it.

Related docs:
- Dedicated servers (admin service side, wire protocol, server password):
  [nivo-city-server/docs/REMOTE_ACCESS.md](https://github.com/SloppyHenry/nivo-city-server/blob/main/docs/REMOTE_ACCESS.md)
- Coordinator (registration, codes, resolving, relay access):
  [nivo-city-coordinator/docs/SERVER_LIST.md](https://github.com/SloppyHenry/nivo-city-coordinator/blob/main/docs/SERVER_LIST.md)

The classic ways stay: home network, direct connect with address and port, own domain with TLS.

## Architecture in the game

```
Game (Godot)                                                    operator's machine
 GameLink ── IrohGameLink ── IrohLink (GDExtension) ══ QUIC ══▶ admin service ──ws──▶ game server
                                  │           (direct or via relay)      (or the game itself as listen server)
                                  └── asks ──▶ coordinator (code → ID, addresses, relay)
```

- **`IrohLink`** (`native/rust/src/iroh_link.rs`) has the same interface as `NetLink` (send and
  receive text messages, state, close). `IrohGameLink` (`src/game/net/iroh_game_link.gd`) wraps it
  as a `GameLink`; `net_dial.gd` picks it based on the address form.
- **`IrohServer`** (`native/rust/src/iroh_server.rs`) is the accepting side for listen servers. It
  reports every finished connection as a link, like `NetServer` does, so the host's game logic sees
  both kinds the same way.
- The protocol logic (messages, `game_message.gd` etc.) stays in GDScript; only the transport comes
  from Rust (see `docs/tech/ADR_RUST_GDEXTENSION.md`). The wire protocol in `native/rust/src/fern/`
  is shared with the admin service.
- iroh's own discovery services are off (`presets::Minimal`); the coordinator takes their place.

## Addresses

The field under Multiplayer accepts (`FernAddress`, `src/game/net/fern_address.gd`):

| Form | Example |
|---|---|
| Invite code | `NIVO-7K3Q-M9XA` |
| Invite link | `nivo://join/NIVO-7K3Q-M9XA` or `nivo://join/<server id>` |
| Server ID | 52 characters Base32 (hex is accepted too) |
| Classic address | `192.168.1.5`, `wss://play.example.org` |

- The code is short and easy to type: 8 characters from an alphabet without 0/O/1/I/L (about
  40 bits). The coordinator assigns it; the operator can re-roll it.
- **"Meine Server" (my servers)** stores the **full ID** (`FernStore`,
  `src/game/client/fern_store.gd`). From the second visit on the code no longer matters, and a
  hijacked code cannot lead to a different server.
- The HUD and the multiplayer menu show whether the connection runs **direct** or **via relay**,
  plus the ping (`src/ui/hud/fern_bar.gd`).

## Server password

Optional, separate from player accounts. It decides who may enter the server at all.

- After the QUIC connection is up (encrypted, server ID verified), the first stream carries the
  password or a stored access token. Only after an `ok` are game streams forwarded.
- The password is only ever checked by the server, never by the coordinator.
- 5 failed attempts, then a 10 minute lock.
- After the first success the server hands out an access token (valid for 30 days), which the game
  stores per server ID. Changing the password invalidates all tokens.
- `src/ui/menu/access_dialog.gd` asks for the password when needed.

## Listen server (hosting in the game)

Probably the most common case: someone starts the game, clicks Host and sends the code. There is
no admin service, so the game does its part itself (`src/game/server/fern_host.gd`).

- **Key and code per world:** the key pair lives in `user://server/<world>/iroh.key`. Hosting the
  same world again gives the same ID and code, so friends find it again under "Meine Server". The
  code is fetched from the coordinator on the first hosting; the host dialog can re-roll it.
- **Registration:** the game registers ID and addresses with the coordinator every 60 seconds while
  hosting and signs off when it stops; otherwise the entry disappears after 2 minutes.
- **Host dialog** (`src/ui/menu/host_dialog.gd`): world name, player limit (default 8, because the
  host often plays over Wi-Fi and has limited upload), optional server password, "show in public
  list" (off by default). After starting, a bar shows the code with copy buttons and how each guest
  is connected.
- **Password:** checked like on dedicated servers, but in the host's game (Argon2id in Rust,
  lock after failed attempts). Hash and token hashes are stored in
  `user://server/<world>/zugang.json`.
- **Accounts:** listen servers keep using local player names with tokens. Central accounts are for
  servers with an admin service.
- **Firewall prompt:** Windows and macOS ask on the first hosting whether the game may accept
  incoming connections. Hole punching usually works with outgoing UDP alone; declining makes relay
  connections more likely.

## Guest IP addresses

The host sees guests' real IPs for bans and logs. Over a direct path that is the peer's address; if
the connection still runs over the relay after 1.5 seconds, the address is reported as
`iroh:<start of node ID>`. Dedicated servers get the IP from the admin service with an HMAC
signature (`FernOrigin`, see the server repository).

## Privacy

- Neither the coordinator nor the relay can read passwords or game content.
- With a direct connection, player and server see each other's IP address, just like with a classic
  address. Players who do not want that can set `relay_only` in their settings
  ([SETTINGS.md](../tech/SETTINGS.md)).
- A server with an ID is reachable through its code but only appears in the public list if the
  operator turns that on.
- The coordinator can ban server IDs; banned IDs are no longer resolved and get no relay.

## Bandwidth

Game traffic per player was measured at about 1 kB/s up and 1.2 kB/s down with 2 players; with 16
guests it can reach about 10 kB/s per player, plus traffic sync
([TRAFFIC_SYNC.md](TRAFFIC_SYNC.md)). The load sits on the **operator's upload**: a full server
needs a few Mbit/s, which slow DSL lines may not have. Relay traffic only applies to the roughly
10–20 % of connections without a direct path.

## Local end-to-end test

Everything on one machine, without a relay:

1. Coordinator (see its repository) on port 24570 with `NPL_PRIVAT_ERLAUBT=1`.
2. Optional: a dedicated game server plus admin service (see the server repository).
3. Start two game clients with
   `NIVO_KOORDINATOR=http://127.0.0.1:24570 NIVO_RELAY=aus godot --path .`.
4. Host in one of them (the code appears at the top right) and enter the code in the other. With a
   server password the access dialog appears. Afterwards the server is listed under "Meine Server".

Tests: `tests/unit/test_fern.gd` (address forms, stored servers per ID, wire protocol).
