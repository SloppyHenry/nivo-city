# Game concept: a life in Neontal

Build mode: [WORLD_EDITOR.md](WORLD_EDITOR.md). Much of this is still a plan; the roadmap at the
end shows the order.

## 1. Core idea

You arrive in the city with almost nothing and build a life. **How** you do that is up to you:
honest work, shady deals, or both. The city reacts: people watch, the police investigate, courts
judge, employers read your criminal record. In the end you change the city itself: you buy land,
have buildings torn down and rebuilt, and start companies.

Three pillars:
1. **Earn:** jobs, gigs, businesses, crime.
2. **Spend:** apartment, furniture, clothes, vehicles, leisure, real estate.
3. **Leave a mark:** reputation, record, property, buildings. What you do stays visible.

## 2. The loops (why you keep playing)

Games that hook you stack goals on several time scales. When one is reached, the next is already
in sight.

| Time scale | Loop | Example |
|---|---|---|
| Seconds | Action → instant feedback | Fries over the counter, coin sound, "+12 CR" floats up, a tip blinks yellow |
| Minutes | Shift or gig → pay and rating | Garbage round done: 3 stars, speed bonus, job experience goes up |
| Evening | Money → purchase → apartment or character looks different | New jacket, sofa, first moped |
| Week | Rent due, promotion, new license | "2 more shifts to foreman", truck license |
| Long term | Housing tier, company, own building | From the shelter to the penthouse, your own tower grows floor by floor |

Building blocks:
- **Next goal always visible:** the phone shows "340 CR to the moped" or "reputation 72/100 for
  the job at the harbor".
- **Visible progress:** the apartment fills up, the garage grows, the character wears their
  achievements. Other players see it too.
- **Small surprises:** tips, rare finds in trash cans, a stranger with a special job, a lucky night
  of street music. The base pay stays reliable.
- **Mastery:** every job has a small skill game and pays better as you get faster.
- **Collecting:** outfit sets, vehicles, furniture series, city achievements ("tried every fries
  stand", "all rooftops on the Broadway").
- **Pressure, but fair:** rent and needs give you a reason to go to work. Failing costs something
  but never throws you all the way back.
- **Unlocks open up the world:** new districts, contacts, buildings, vehicles, jobs.

Limits we set ourselves: **no real money, no loot boxes, no penalty for taking a break** (no daily
streaks that expire). The pull should come from the game, not from pressure.

## 3. Who am I? The life screen

Instead of a single score there are several values. The "Ich" (me) app on the phone shows them all:

| Value | Range | What for |
|---|---|---|
| **Standing** | 0–100 | How citizens see you. Opens good jobs, loans, apartments, later elections |
| **Street cred** | 0–100 | Reputation in the underworld. Opens shady jobs, fences, crews |
| **Heat** | 0–5 neon sirens | Current manhunt. Drops when you lie low |
| **Record** | list | Convictions. Background check for employers, probation, expiry |
| **Credit rating** | A–E | Loans, leases, installment plans at the car dealer |
| **Skills** | 0–10 each | Driving, fitness, music, tech, cooking, dexterity (locks, pockets), talking |
| **Assets** | CR | Cash (can be stolen) and bank account (safe, but traceable) |

Together they make a **life path title** that keeps changing, e.g. "street musician", "respectable
professional", "small-time crook", "éminence grise", "entrepreneur" or "city legend". Standing and
street cred do not exclude each other. Having both high means a double life: risky, but lucrative.

## 4. Honest work

Every job is **data** (`JobDef`: place, clothing, vehicle, mini-game, pay per level,
requirements), so new jobs need no new code. Every job has three levels: helper → professional →
manager. As manager you can take over the business.

| Tier | Job | Core gameplay | Requirement |
|---|---|---|---|
| Street | Begging | Pick a spot (foot traffic, competition), write a sign, weather and time of day matter | – |
| Street | Street music | Rhythm game, buy and upgrade instruments, the crowd grows, unlock songs | – |
| Street | Collecting bottles, handing out flyers | Route, searching trash cans, random finds | – |
| Entry | Fries stand, snack bar, pizza baker | Order game at the counter: sequence, speed, don't burn the fryer | – |
| Entry | Street sweeping | Sweeper or broom, clean an area, the street visibly gets cleaner | – |
| Entry | Bike courier, newspapers | Time versus route, shortcuts through backyards | bicycle |
| Driver | Garbage collection | Push bins, drive the truck, recycling yard | driver's license |
| Driver | Taxi, bus, delivery, towing | Passengers with wishes, timetable, stacking parcels | driver's license, bus/truck license |
| Driver | Elevated train | Hit the stops exactly, announcements | license |
| Trade | Mechanic, painter | Find faults, swap parts, apply paint | tech 2 |
| Trade | Window cleaner on high-rises | Steer the gondola, wind, height | fitness 2 |
| Trade | Construction worker, crane operator | Work on real construction sites (section 9) | crane license |
| Service | Security guard, bouncer, bartender, DJ | Check IDs, mix cocktails, fill the dance floor | – |
| Service | Paramedic, fire brigade | Calls in the city, race against time | training |
| Service | **Police** | Patrol, arrests, investigations against NPCs and players | clean record, training |
| Special | Expanding a data center | Install racks, lay cables (connection puzzle), cooling | tech 4 |
| Special | Wind turbine maintenance | Climb the tower, repair the nacelle, bonus and risk in storms | tech 3, fitness 4 |
| Special | Power plant technician | Keep values in range in the control room, fix faults | tech 6 |
| Special | Harbor: crane, forklift | Stack containers, unload ships in time | crane license |
| Special | Photographer, journalist | Photo mode: find events, sell pictures | camera |
| Special | Lawyer | Defense in court (section 6), also for other players | studies (evening classes) |
| Self-employed | Food truck, shop, bar, garage | Purchasing, prices, staff (NPCs, later players) | capital, business license |
| Self-employed | Construction, demolition, real estate | Orders from NPCs and players | capital, standing |

Plus: **job center** (job board, courses, licenses), **evening school** (skills), **work clothes**
as part of the character.

## 5. Shady deals

Jobs come from **contacts**: shady figures in backyards, at the harbor, in arcades and bars, later
via burner phone. There are contacts in **every** district with their own characters. Crime is
deliberately not tied to one neighborhood or background.

| Tier | Deed | Core gameplay | Risk |
|---|---|---|---|
| Small | Pickpocketing | Walk behind someone, timing game, watch for glances | witnesses |
| Small | Shoplifting, cracking vending machines | Watch cameras and staff | cameras |
| Small | Graffiti, fare dodging | Tags on walls (they stay visible!), ticket inspectors | heat 1 |
| Medium | Stealing cars | Pick the lock (dexterity), alarm, fence it or repaint and keep it | license plates, heat 2 |
| Medium | Burglary | Scout when nobody is home, safe-cracking game, loot to the pawn shop | traces, neighbors |
| Medium | Robbery | Threaten the victim, escape | witnesses, heat 3 |
| Medium | Forging documents | Back-room workshop: paper, stamps, printing (precision game); customers want IDs, licenses, certificates | poor quality gets caught |
| Medium | Fencing, smuggling | Pick up goods at the harbor, get them through checks | checkpoints |
| Medium | Illegal street races, betting shop | Races on city streets, stakes | police |
| Medium | Blackmail | Collect evidence (photo mode), deliver a letter, the handover | police trap |
| Big | Jeweler, armored truck | Planning: scouting, gear, escape route | heat 4 |
| Big | **Bank robbery**, museum art heist | Multi-step plan with a crew (NPCs or players): driver, hacker, safe, lookout | heat 5 |
| Ongoing | Money laundering | Clean dirty money through your own business | tax audit |

**No killing.** Conflicts end with a knockout, escape or arrest. Whoever gets knocked out loses
part of their cash, which goes into a **community fund** of the city. Threats use replicas, a
crowbar or bluff.

Dirty money is its own currency that must be laundered before you can openly buy big things with
it.

## 6. Police and justice

A crime, step by step (each step is its own testable state):

1. **Perception:** citizens with line of sight become witnesses; cameras at shops and junctions
   record (visible, so you can avoid or cover them).
2. **Traces:** fingerprints (without gloves), license plates, clothing, face (a mask helps). Traces
   fade over time.
3. **Report → heat:** emergency call, a patrol arrives. Heat decides how many units come and how
   persistent they are.
4. **Escape or surrender:** lie low (backyards, change clothes, repaint the car, hideout), or turn
   yourself in (milder sentence).
5. **Arrest:** handcuffs, van, station, fingerprints, cell, interrogation (dialogue game: stay
   silent, confess, lie).
6. **Investigation:** for serious crimes detectives keep investigating later; house searches are
   possible, loot can be seized.
7. **Lawyer:** public defender (free, mediocre) or a law firm (expensive, good). Later players as
   lawyers.
8. **Court:** a short scene in the courtroom. Evidence is listed, witnesses testify, you choose a
   strategy. The outcome depends on evidence, lawyer, prior convictions and talking.
9. **Verdict:** acquittal, fine, **community service** (street sweeping, garbage), probation
   (conditions, probation officer), prison.
10. **Prison:** a playable place of its own with cell block, yard, canteen, workshop jobs, contacts
    for later and fitness. Time runs fast, good behavior shortens it. Breaking out is a rare big
    job.
11. **Afterwards:** entry in the record, worse background check, probation conditions. Staying
    clean long enough gets the entry deleted.

Institutions: patrol police, detectives, traffic police (speed cameras, tickets, towing), ticket
inspectors, prosecutors, court, prison, probation service. Corruption is possible but dangerous:
bribery can be reported itself.

Honest players feel the system too: parking tickets, speed cameras, fines for running a red light.

## 7. Life in the city

**Needs (light, no game over):** hunger, energy, mood. Empty values make you slower and lower your
pay and luck, nothing more.

| Area | Options |
|---|---|
| Food | Fries stand, diner, noodle bar, pizzeria, restaurant (expensive = better mood), supermarket and cooking yourself |
| Sports | Jogging (tracks with best times), gym, boxing hall, basketball and skating in the park, swimming pool, bike races |
| Leisure | Cinema, club (dance rhythm game), arcade with playable machines, bowling, karaoke, concerts, pool |
| Care | Hairdresser, tattoo studio, clothing stores, laundromat |
| Social | NPC acquaintances, contacts, pets, inviting friends, parties at home |
| Services | Bank (account, loan, safe deposit box), pawn shop, doctor, hospital, city hall, job center |
| Events | City festival, street races, blackouts, garbage strike (streets visibly get dirty), raids |

**Game time:** a clock for shifts, opening hours, rent and prison time (1 game day ≈ 24 min,
adjustable). The world is **always night**; the clock only changes schedules, not the light.

**Currency:** prices define what "a lot of money" is. Anchors: bread roll 1 CR, fries 4 CR, snack
bar menu 8 CR, one night in a shelter 10 CR, shared-flat room 120 CR per week, a shift at the fries
stand 40–60 CR, used bicycle 80 CR, moped 600 CR, used car 3,000 CR, penthouse 250,000 CR. **You
start with 200 CR**: enough for a few days, not for a room.

## 8. Property

**Housing** (each tier bigger, with a view and more room in the furniture editor): street/shelter
→ shared-flat room → studio → apartment in a tower → loft → penthouse → villa. Weekly rent, buying
possible, loans depend on the credit rating. If you don't pay rent you get evicted (furniture goes
to storage, it is not lost).

**Furniture editor** (same idea as the build mode): grid in the apartment, furniture from a
catalogue, rotate, colors from `NeonPalette`, lighting mood. Furniture gives small bonuses (bed =
energy, kitchen = cooking, weight bench = fitness).

**Clothing:** characters are made of parts (head/hair, top, jacket, trousers, shoes, accessories).
Shops in each district with their own fashion, rare items through achievements and jobs. Clothing
matters: work clothes are required for some jobs, masks and hoods make witness statements harder, a
suit helps in court and in job interviews.

**Vehicles:** bicycle → moped → used car → new car → sports car. Buy at the dealer (also in
installments) or steal. Fuel, repairs, insurance, tuning (paint, rims, neon underglow, engine),
garage with spaces depending on the housing tier.

## 9. Changing the city: demolition and new buildings

The ultimate goal: rebuilding the city itself. Every phase is visible and takes game time:

| Phase | What you see | Duration |
|---|---|---|
| 1. Buy a lot | Real estate agent, contract, "sold" sign | immediate |
| 2. Building permit | Building type from a catalogue, costs, approval (standing helps, bribery works) | 1 game day |
| 3. Hire a demolition company | Offers with price and speed | – |
| 4. Fencing off | Construction fence, sign, containers, tenants move out | ½ day |
| 5. Stripping | Windows go dark, debris flies from windows into containers | ½ day |
| 6. Demolition | Excavator or **wrecking ball** on a crane, the building disappears from the top down, dust clouds, broken edges | 1 day |
| 7. Clearing | Rubble pile, loaders, dump trucks drive off, empty pit | ½ day |
| 8. Hire a construction company | Offers; more money = more workers = faster | – |
| 9. Foundation | Excavator digs, concrete mixer, rebar | ½ day |
| 10. Shell | **Floor by floor**, the tower crane grows along, scaffolding and nets rise, workers walk and work on the levels | 1 floor per ½ day |
| 11. Facade and interior | The facade appears, windows light up one by one | 1 day |
| 12. Scaffolding down, opening | Neon sign on, fireworks, tenants or own use (shop, rent out apartments) | – |

You can work on the site yourself as a construction worker or crane operator (section 4), which
speeds it up and pays.

**Technique (no intermediate models per building needed):**
- Demolition and shell construction use a **cut shader**: the finished model is hidden above a
  height, the cut edge gets a broken or concrete look. The height steps per floor.
- Scaffolding, nets, crane and fence are built **procedurally from kit modules** around the
  building's footprint.
- Workers are pooled figures in construction clothes with simple animations on waypoints per level.
- The state lives in the map (`karte.json`, build mode format): lot, building, phase, start time. So
  it works in multiplayer and survives saving.

## 10. Multiplayer

- **The server decides about money, property, record, heat and construction sites.**
- **Structure:** the game has a server part (rules and game state) and a client part (graphics,
  controls, sound). In single player both run **in the same Godot process**; all requests go the
  same way they would over the network. With friends the same game also opens a network port
  (listen server). For a persistent city the game runs without graphics as a dedicated server.
- **Clear authority:** game state, money and property never live on the client, not even your own
  character and inventory. Clients send requests ("buy", "pick lock"); the server checks and
  decides. Only your own movement is calculated by the client, and the server checks it for
  plausibility. In single player the save is a local file that only the server part writes.
- **Sign-in:** on a server with user name and password (or a central account), none in single
  player.
- **AI traffic and pedestrians:** the server simulates them and the clients display them
  ([TRAFFIC_SYNC.md](../multiplayer/TRAFFIC_SYNC.md)).
- **Roles between players:** police versus crooks, crews for heists, lawyers in court, bosses hire
  players, construction companies build for others, traders trade.
- **Crimes between players are possible everywhere.** Only your apartment and property are safe
  while you are offline.
- **Later:** city council and mayoral elections, taxes, shared big projects (stadium, elevated
  train line).

## 11. Systems the game needs

`GameClock`, `Needs`, `Wallet` (cash, account, dirty money), `JobDef` + `JobRunner`, `MissionDef` +
contacts, a mini-game framework (one interface for counter, rhythm, lock, safe, forgery, cables),
`Reputation` (standing, street cred, credit rating), `CrimeEvent` + witness perception + cameras,
`Heat` + police AI, `JusticeCase` (a case from offense to verdict), `Record`, inventory, property
(apartment, vehicles, lots), interaction points on facades, `ConstructionSite` (phases, cut
shader, kit), saving in sections. Everything data-driven (JSON), so jobs, crimes and shops can grow
without code.

## 12. Design decisions

1. No killing. A knockout costs part of your cash, which goes into the community fund.
2. You start with 200 CR; prices follow the currency anchors in section 7.
3. Always night.
4. The server decides about money; in single player it runs in the same process (section 10).
5. Crimes between players everywhere.
6. Servers have accounts with user name and password, several characters per account, configurable
   registration, privacy built in.
7. A web UI for server administration from a separate admin service next to the game server.
8. A "Multiplayer" menu with direct connect, server search and invite codes.
9. Name, player limit and other rules are set per server ([SERVER_RULES.md](../multiplayer/SERVER_RULES.md)).
10. Connections are encrypted.
11. Starting money, crimes between players, killing and always night are configurable per server;
    1, 2, 3 and 5 above are the defaults.

Open: what is the community fund spent on?

## 13. Roadmap

| Step | Content | Playable afterwards |
|---|---|---|
| 1 | Framework: server and client part in one process, profile, game state on the server, title → profile → world, `GameClock`, `Wallet` | – |
| 2 | Avatar editor, your own character in the city | own character |
| 3 | Shelter and first apartment, needs, phone with the "Ich" app | living |
| 4 | First loop: street music, fries stand, street sweeping; snack bar food; clothing store | **first real game** |
| 5 | Buying vehicles, driver's license, courier and taxi | mobility |
| 6 | Petty crime, witnesses, heat, police | second path |
| 7 | Full justice: station, lawyer, court, verdict, community service, prison | consequences |
| 8 | More jobs and gigs (data), contacts, car theft, forgery | breadth |
| 9 | Furniture editor, housing tiers | home |
| 10 | Lots, demolition, new buildings, own company | changing the city |
| 11 | Big heists with a crew | highlights |
| 12 | Multiplayer with an authoritative server | together |
