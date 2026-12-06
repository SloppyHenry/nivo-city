# Server rules and settings

Every server can be configured in the admin service's web UI
([nivo-city-server](https://github.com/SloppyHenry/nivo-city-server/blob/main/docs/ADMIN_SERVICE.md)).
The game server stores and enforces the rules; the game receives them when connecting and only
displays them.

## Principles

- Every rule has a default, limits, and takes effect either immediately or after a restart.
  Invalid values are rejected, changes are logged.
- All rules are described in one place as data; validation and UI are generated from it.

## Available today

| Group | Settings (default) |
|---|---|
| Server | Name, description, welcome message, game port (24560), player limit (16), join password, map (`neontal`) |
| Server list | Show in the public list (off), public address, list service |
| Access | Registration (`einladung` = invite only, or `offen`), whitelist only (off), e-mail confirmation before playing (on) |
| Chat | Chat on, chat history size |
| Log | Retention in days (30) |
| E-mail | SMTP server, port, user, password, sender |

## Planned

| Group | Rules (default) |
|---|---|
| Server | Reserved slots for admins (1), maintenance mode |
| Access | Characters per account (3), kick when idle |
| Economy | Starting money (200 CR), factor for wages and prices (1.0), limit for transfers between players |
| Time | Game hours per real minute (1), always night (on), clock stops when nobody is online (on) |
| Player vs. player | Crimes between players (on), killing (off), protection time for new characters, protected zones |
| Police and justice | Police strength, factor for fines and prison time |
| World | Traffic and pedestrian density, building and demolition by players |
| Community | Word filter, rules text that players accept when they first join |

The game design decisions in [GAME_CONCEPT.md](../concepts/GAME_CONCEPT.md) are the defaults; every
server may change them. A rule only shows up in the UI once both of its settings are implemented.
For example, turning off "always night" needs a full day cycle (light, sky, models checked in
daylight), and turning on killing needs rules for respawn, loss and repeated kills.
