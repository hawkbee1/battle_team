# Milestone 7: client

Goal: a player plays the battle of M6 in the app, and the designer has pictures and video to show. The app signs the player in, opens into the 3D battle, and sends orders through `battle_client`; the host decides everything, as before. The milestone is built **from the playtest** (hawkbee `docs/battle_team/playtest.md`), by steps the designer can see: behaviour first, optimization only from the measurements of Issue 13 (designer, 2026-11-09). The first versions use only part of what the backend offers; what the interface does not show yet stays host-side, unchanged. Stack from M2: `stack/04` (rendering, frame budget, devices), `stack/03` (updates, interpolation, clock sync), `stack/06` (accounts), `stack/08` (what the client computes, client trust), `stack/07` (principles).

Each issue below is one agent work session (hawkbee `docs/battle_team/`).

## Packages
| Package | What it gains | Created in |
|---|---|---|
| `battle_team` (the app) | The battle screen grown from the playtest, accounts, orders, fog, chat. | — |
| `battle_client` | The order pre-check for display (stack decision 8), logging. | M6 |
| `battle_rules`, `battle_host` | The AP recovery delay (decision 238), the test unit (decision 239), the chat and ping messages; the night war's rule changes (Issues 22 to 25). | M3, M5 |
| `battle_protocol` | Pings, map markers, team chat (Issue 10); orders waiting only for their weapon (Issue 15). | M5 |
| `battle_stats`, `battle_backend` | The players' battle log (Issue 18); the whole log of an ended battle (Issue 20). | M5 |

## Conventions
- Those of M5 and M6 (`milestones/m5-simulation-host.md`, `milestones/m6-networking.md`): one repository per package, 100 % line coverage, numbers only in `plan/data`, rule IDs in test names, ports and adapters, sizes against estimates for new messages, nothing hidden leaves the host, a client is never trusted.
- **SOLID, with the Gang of Four patterns named.** Benchmarks come after behaviour (Issue 13), so every seam a measurement might change — how units and terrain are drawn, interpolation, the transport — is behind an abstraction (Strategy, Factory, Observer, Adapter…), the pattern named in the doc comment. Swapping an implementation after a benchmark must not touch its callers.
- **The client never decides rules** (decision 3, stack decision 8). It pre-checks orders with `battle_rules` only to display costs and refusals early; the host's answer wins.
- **Nothing the section does not see reaches the screen or the client's logs** (decision 237). Each issue that draws or logs new state proves it with a test.
- **Localized**: every user-facing string in English and French (the app's ARB files).
- **Showable**: each session ends with the app runnable and a screenshot or recording in its session log.

---

## Issue 1: Normal launch, from the playtest
Rules: decisions 3, 5, 236; Q-MAP-22; stack decisions 4, 7.
Package: `battle_team`.
Depends on: the playtest (merged).

- The playtest feature (`lib/playtest/`) becomes the app's battle feature, layered (a repository over `battle_client`, a bloc, the 3D view behind the rendering seams of the conventions). The `development`, `staging` and `production` flavors open into the battle of their configuration after sign-in; until Issue 12, sign-in stays the `env/` file of the playtest. The playtest flavor remains a thin entry over the same feature.
- The **Flame scaffold leaves the app** (stack decision 4, designer 2026-11-09): the Flame dependency, `lib/game/` and the scaffold screens tied to it.
- The map's attribution is shown where the map is (Q-MAP-22): the battle screen's credits entry, from `map.yaml`.

Acceptance criteria:
- The development flavor signs in and plays the playtest battle as the playtest flavor did; Flame is out of `pubspec.yaml`.
- The battle feature is layered and its bloc tested without a socket (recorded streams, as battle_client's tests).
- A screenshot in the session log.

## Issue 2: The test unit and the AP recovery delay
Rules: decisions 238, 239; COMBAT-02, UNIT-44; Q-UNIT-26.
Packages: `battle_rules`, `battle_host`, `battle_team` (`plan/data`).
Depends on: nothing (runs beside Issue 1).

- `battle_rules` and `battle_host` read AP recovery as `ap.recovery_delay_s` (the delay to gain one AP), from the battle's settings when they override the default (decision 238). `data/battle.yaml` already holds the new key.
- The test unit in `data/units.yaml` (UNIT-44, Q-UNIT-26's assumptions), allowed only where the battle setting `test_units` is on; the host refuses buying it elsewhere.
- `battle_host tool/playtest.dart` creates testing battles: `test_units` on, a short recovery delay, and blue's opening buys a test unit.

Acceptance criteria:
- A battle with a 1 s recovery delay moves a soldier continuously; the default battle is unchanged (3600 s).
- Buying a test unit in a battle without `test_units` is refused; with it, the unit holds 10,000 AP and every action.
- The playtest battle plays with a test unit and a short delay; every later issue tests against it.

## Issue 3: Logging
Rules: decision 237 (logs show nothing hidden); stack decision 7.
Packages: `battle_team`, `battle_client`, hawkbee `packages/appwrite_api_client`.
Depends on: 1.

- One small logging setup on `package:logging`: per-class loggers, one formatter, readable in logcat and the console, quiet in release. It replaces the TEMP prints the phone playtest needed (reverted with hawkbee1/hawkbee#69).
- `battle_client` logs its connection lifecycle (attempts, credential kind, host address, socket end reasons, refusals) behind its port; the app logs bloc errors and order refusals.
- The format is what the hawkbee `watch-debug-session` skill reads: stable prefixes, one line per event, errors marked.

Acceptance criteria:
- A playtest run on a phone shows sign-in, host lookup, socket and order lifecycles in logcat; a forced failure (host down) is found from the logs alone.
- Nothing a section does not see appears in any log line (decision 237).

## Issue 4: View from a unit
Rules: decision 5; MAP-04; COMBAT-14 (the basis; aimed fire is Issue 5); stack decisions 3 (move stream rate), 4.
Package: `battle_team`.
Depends on: 3.

- First-person control of one selected unit through its eyes: enter from the unit, leave back to top-down. The camera seam of the conventions carries both modes.
- Movement in first person uses the move stream rate of `stack/03`; the AP shown between updates comes from `battle_client` (clock sync, stack decision 8).
- What the unit's section does not see is not drawn, in either mode.

Acceptance criteria:
- Top-down and first person switch on the playtest battle on a phone; a recording in the session log.
- The first-person rate and its traffic are recorded next to `stack/03`'s estimate.

## Issue 5: Fire
Rules: COMBAT-11 to COMBAT-26 (seeing, hitting, damage, weapons), COMBAT-57, COMBAT-58; decisions 183, 234, 237; UNIT-38 (refused actions).
Packages: `battle_team`, `battle_client` (pre-check).
Depends on: 4.

- The orders `Fire`, `FireAtPosition`, `FireAimed` (first person, Issue 4), `Reload`, `SwapWeapon`; the weapon, its ammunition and reload state shown on the selected unit.
- Shots and bursts drawn from the stream's events; hits shown, including a hit on a seen unit by an unseen shooter, with nothing of the shooter (decisions 234, 237).
- Refusals (AP, range, ammunition, an action the unit cannot do) surfaced where the order was given.

Acceptance criteria:
- A test unit fires each way at the stored streams and on the playtest battle; hits and unseen hits drawn as decisions 234/237 demand, proven over a scripted battle.
- A recording in the session log.

## Issue 6: Storage: view, store, unstore
Rules: HQ-29, HQ-31 to HQ-36, HQ-39, HQ-46; decisions 110, 120, 125, 204.
Package: `battle_team`.
Depends on: 1 (and 2 for fast testing).

- A storage view: the stored units, the portal, the deploy cost, the 24-hour lock and its remaining time, the blocked-by-enemy state; prisoners listed.
- `Store` (with the recall delay from afar), `Recall`, and `Deploy` from the view (the playtest's Deploy moves here).
- Designer, 2026-12-16: storing, recalling and deploying a unit are sent only once the player confirms the order.

Acceptance criteria:
- Store, recall and deploy from the view on the playtest battle; a blocked deployment (enemy within 20 m) and the lock shown with their reasons.
- A screenshot in the session log.

## Issue 7: Buy
Rules: ECO-04 to ECO-07, HQ-42, HQ-46; COMBAT-27; decisions 129, 130, 147, 205, 210.
Packages: `battle_protocol`, `battle_host`, `battle_client`, `battle_team`.
Depends on: 6.

- What can be bought comes from the host, never from data in the app (designer, 2026-11-10): a `Roster` message with the whole view — the unit types the battle allows (the test unit only when `test_units` is on), their prices, the weapons and theirs — under M6's conventions (samples, both encodings, sizes).
- The section's money shown; `BuyUnit` from the roster with prices, `BuyWeapon` for a unit. The guild camp (`BuyGuildCamp`) and the skill tree (`BuyNode`) wait for a later progression session.
- Refusals (money, room, lock, enemy at the portal) surfaced.

Acceptance criteria:
- Buying a unit and a weapon on the playtest battle, prices from `data/`; each refusal shown with its reason.
- A screenshot in the session log.

## Issue 8: Move: path preview and AP cost
Rules: COMBAT-03, COMBAT-06; `specs/10-map-and-terrain.md` sections 3 (movement) and 4 (water); decision 236; stack decision 8.
Packages: `battle_client` (pre-check), `battle_team`.
Depends on: 1 (and 2 for fast testing).

- The order pre-check of stack decision 8, in `battle_client` (as M6.7 planned): before sending a move, the path and its AP cost from `battle_rules` on the client's map data, for display only.
- The preview drawn before confirming; the moving unit keeps gliding to its arrival (decision 236); the cost against the unit's AP, and a move beyond them shown refused (COMBAT-06). A destination taken by a unit the section sees is shown as refused before sending (MAP-50); the pre-check knows nothing of unseen units.
- The host's answer wins: a divergence is shown, not argued.

Acceptance criteria:
- The preview's path and cost equal the host's refusal boundary on scripted cases (grass, slope, road, water).
- A recording in the session log.

## Issue 9: Fog shading and alerts
Rules: MAP-27, MAP-29, MAP-33, MAP-49; RELIC-10, RELIC-16; decisions 232, 233, 235, 237.
Packages: `battle_protocol`, `battle_host`, `battle_client`, `battle_team`.
Depends on: 4.

- The ground shaded by what the section sees now. Sight depends on the terrain (MAP-26, decision 235), so the client runs `battle_rules`' vision — the host's own code, for display only (stack decision 8) — over the map heights it already holds, from inputs the host sends for its own units: each one's effective sight range and the weather, added to the private view under M6's conventions. Nothing of other units feeds the shading (decision 237). Never-seen differs from seen-once; units out of sight disappear (they already do).
- Alerts surfaced: the relic alert (also on connect, decision 233) and the victory countdown (RELIC-16), with what MAP-49 makes known to all.

Acceptance criteria:
- The shading matches the section's visible set over a scripted battle; no clue about the unseen (decision 237).
- A recording with two sections seeing differently, in the session log.

## Issue 10: Pings, map markers and team chat
Rules: SOC-34, SOC-36, SOC-37; decision 123; stack decision 3 (sizes).
Packages: `battle_protocol`, `battle_host`, `battle_client`, `battle_team`.
Depends on: 1.

- New messages (M6's conventions: samples, both encodings, sizes against `stack/03`): a ping and a map marker to the team, team chat with history (SOC-36). Nothing crosses teams (SOC-34).
- The Discord sync of team chat (SOC-37) waits for the bridge (`battle_discord_bridge`, stack decision 7): the message design must not block it.
- In the app: ping and marker placed on the map, chat as a panel over the battle.

Acceptance criteria:
- Two clients of one team exchange pings, markers and chat on the loopback interface; a third, enemy client receives nothing of them.
- Encoded sizes recorded next to `stack/03`; a recording in the session log.

## Issue 11: Unit filters
Rules: Q-MAP-27 (a seen unit shows its team); decision 21.
Package: `battle_team`.
Depends on: 1.

- Filters over what is drawn and listed: my units, friendly units, enemy units, my guild's units. A filter hides; it never reveals (decision 237). The guild of a friendly section, if the view lacks it, extends the protocol under M6's conventions.

Acceptance criteria:
- Each filter on the playtest battle with two sections; a screenshot per filter in the session log.

## Issue 12: Accounts: sign up, sign in, log out
Rules: decisions 126 (later), 220; stack decision 6.
Package: `battle_team`, hawkbee `packages/appwrite_api_client`.
Depends on: 1.

- Sign up, sign in and log out on Appwrite (email and password), the session kept across restarts; the battle entered from the account's section (`EnterBattle` is the host's, decision 220). The `env/` sign-in of Issue 1 remains for the playtest flavor only.
- The newcomer flow (guild choice, SOC-03) and Discord linking (decision 126) wait for their own sessions.

Acceptance criteria:
- A new account signs up, enters the battle its section is in, logs out and back in on a phone; wrong passwords and an unreachable Appwrite surfaced.
- A recording in the session log.

## Issue 13: P-05 and P-06, the rendering benchmarks
Rules: none new; P-05, P-06; stack decisions 4, 5.
Package: `battle_team` (and `linux/` platform folder, stack decision 4).
Depends on: 9 (fog and units drawn as they will be).

- P-05: 1,000 units on screen in profile mode, UI and raster threads apart, on the designer's devices (`stack/04`); the slowest becomes the reference. P-06: tile loading, first frame, tile memory, a crater applied.
- The `linux/` platform folder is added (stack decision 4).
- Results to `stack/04` and `stack/05`; the fixes, in the order of the flutter_scene performance method, are planned as follow-up sessions from the measurements, through the seams the conventions kept.

Acceptance criteria:
- P-05 and P-06 committed in `performance-tests.md` with the reference device named; `stack/04`'s risk paragraph replaced by measurements.

## Issue 15: A unit spends only the AP it has
Rules: COMBAT-06, MAP-20, HQ-14; decisions 228, 245; Q-CBT-41 (assumed: an order may still wait for its weapon, never for AP).
Packages: `battle_rules`, `battle_host`, `battle_protocol`, `battle_client`, `battle_backend` (vendored copies), `battle_team` (app texts).
Depends on: nothing.

- An order that costs more AP than the unit has when it is given is refused, with one refusal code: shots, role actions, capture and push contributions, pick-ups, deploys, moves and the HQ's moves. No order waits for AP; a move no longer goes on at the recovery rate once the AP run out.
- An order may still wait for its weapon (rate of fire, reload): `UnitPrivate.waiting` keeps only those.
- `OrderPreCheck` refuses the same orders for display; the AI agents (`ModelAgent`'s prompt, `NearestEnemyAgent`, the server-managed units' fire check) expect the refusal instead of the wait.

Acceptance criteria:
- A soldier with 30 AP is refused a 31 m move on grass and accepted a 30 m one; with 4 AP it is refused a 5 AP shot, and accepted once it has recovered one AP.
- A shot that waits for its weapon still shows in `waiting` and runs.
- The pre-check and the host refuse the same orders on scripted cases.

## Issue 16: The mortar and the motorbike scout
Rules: decisions 242, 243, 244; COMBAT-55; UNIT-34, UNIT-38; Q-UNIT-28, Q-UNIT-29.
Packages: `battle_team` (`plan/data`, app), `battle_rules`, `battle_host`, `battle_protocol`, `battle_stats`, `battle_client` (tests and samples that name the artillery unit).
Depends on: 15 (one package at a time).

- `data/units.yaml`: the artillery type's unit is the **mortar**, on foot, not tracked, with a `mortar` weapon (bombard, splash) and no `anti_tank`; the **scout** rides a motorbike (`wheeled`). Their numbers are suggested defaults, tuned in testing (designer, 2026-11-30).
- Pounding is one `FireAtPosition` per order (decision 244): no standing order.
- The app draws and sounds the mortar and the scout with the models it has until their own exist.

Acceptance criteria:
- The data loads and validates; every package's tests pass on the real files.
- A mortar pounds a place on a testing battle: one shot, splash and crater.

## Issue 17: Orders: the unit, then the action, then the place
Rules: decisions 3, 237, 244, 245; UNIT-38; COMBAT-06; the approved mockups (designer, 2026-11-30).
Package: `battle_team`.
Depends on: 15, 16.

- Choosing a unit shows a short card (HP, AP, weapon) and a bar of its own actions only: move, fire, pound (the mortar), the `actions` of its type, unit view and store. **Actions are icons**, each with its name as a tooltip and an accessibility label; an action the unit's AP or state can't pay for is off and says why (the pre-check).
- Choosing an action puts the map in an aiming mode: range, valid targets, how far the AP reach and the cost under the pointer, then a preview to confirm, or Escape to cancel. A plain tap on the ground no longer gives an order.
- A right-click (web, desktop) or a long press (phone) on the map opens the chosen unit's actions possible at that place.
- Shown at last: an order waiting for its weapon, and how full the team's capture pot of a relic is (`RelicView.capture`).

Acceptance criteria:
- Each mockup's screen reproduced on the playtest battle, on the web and a phone width; screenshots in the session log.
- No order sent by a tap on the ground; every action reachable by keyboard and screen reader.

## Issue 18: The players' battle log
Rules: decisions 83, 143, 234, 237; UNIT-32.
Packages: `battle_stats`, `battle_host`, `battle_backend`, `battle_team`.
Depends on: 17.

- During a battle the host records each section's view of each logged event, from the same visibility the update stream uses (decisions 234, 237: no unseen shooter).
- After a battle, `BattleLog` writes the whole log as one file in `bt_battle_logs` (Issue 20); players have no access to the bucket and read it through the backend.
- A "Battle log" screen: datetime, section, unit, action, result, with the players' names, not their accounts.

Acceptance criteria:
- On a scripted battle, a section's record holds a hit by an unseen shooter without the shooter, and nothing of units it never saw.
- A player outside the battle can't read its log.

## Issue 19: Filter and order the battle log
Rules: decision 249.
Packages: `battle_team`.
Depends on: 18.

- A field above the log keeps the lines whose texts hold every word typed, in any case and order.
- A tap on a column's name orders the lines by it, ascending, then descending; a phone, with no header, has a menu for it.

Acceptance criteria:
- A screenshot of a filtered and of an ordered log, on the web and a phone width.

## Issue 20: The whole log after the battle
Rules: decision 249.
Packages: `battle_stats`, `battle_host`, `battle_backend`, `battle_team`.
Depends on: 18.

- When a battle has ended, the host writes the whole log of the battle (`BattleLog` with no section) as one file in `bt_battle_logs`, in place of the section logs.
- `bt_battle_log` answers any player who had a section in an ended battle with the whole log, the lines naming their players; the bucket stays closed to players.
- The "Battle log" screen of an ended battle shows the whole log.

Acceptance criteria:
- On a scripted battle, the whole log holds the events of both teams, shooters included, that a section's record lacks; a player outside the battle is refused.

## Issue 21: The battle log during the battle
Rules: decision 249, decisions 234, 237.
Packages: `battle_protocol`, `battle_host`, `battle_client`, `battle_backend`, `battle_team`.
Depends on: 19.

- A button on the battle screen opens the log of the player's section so far, cut to what it learned (the record of M7.18, no second fog); it can be read again for the lines since.
- The client asks the host over the socket; the host answers from its own record. The players' names come from the backend, which holds the Users scope the host's key lacks.

Acceptance criteria:
- On a scripted battle, the log read during the battle holds a hit by an unseen shooter without the shooter, and nothing of units the section never saw; the same log read after the battle is a prefix of the section's final log.

## Issue 22: A deployment needs room under the section cap
Rules: UNIT-39, UNIT-40, HQ-33; decision 252 (designer, 2026-12-12, to record).
Packages: `battle_team` (plan, app), `battle_rules`, `battle_host`.
Depends on: nothing.

- Decision 252: *A stored unit deploys only if the section has room under its cap (UNIT-39). The commander deploys whatever the count: he counts in the cap and is the first out.*
- The host refuses such a deployment with `no_room`, as it refuses such a purchase. The client's pre-check and the app's storage panel already refuse it.
- The storage panel shows how many units are on the field against the cap.

Acceptance criteria:
- A section with 5 units on the field at commander level 1 is refused the deployment of a stored soldier (`no_room`); its commander, stored with the whole section, deploys.
- The pre-check and the host refuse the same deployments on scripted cases.

## Issue 23: A relic is captured as soon as its pot is full
Rules: RELIC-05, RELIC-06, RELIC-08, RELIC-09; decision 251 (designer, 2026-12-12, to record), revising decisions 97, 170 and 173; decision 179.
Packages: `battle_team` (plan, app), `battle_rules`, `battle_protocol`, `battle_host`, `battle_client`, `battle_backend` (vendored copies).
Depends on: 22 (one package at a time).

- Decision 251: *A relic is captured the moment its team's capture pot is full. There is no capture duration. An enemy within the radius still blocks contributions and empties the pot (RELIC-06, RELIC-08); the XP is shared when the pot fills (decision 179).*
- `capture.duration_s` leaves `data/battle.yaml`; the timer leaves the rules, the host, its snapshots and the wire.
- The app and the AI player's view stop showing a countdown.

Acceptance criteria:
- The contribution that fills a pot captures the relic in the same tick; the XP is shared then.
- An enemy entering the radius before the pot is full still empties it.
- The wire format changes: the hosts and the app are rebuilt together.

## Issue 24: A resurrected commander comes back with his default weapon
Rules: UNIT-28, UNIT-29, COMBAT-29; decision 253 (designer, 2026-12-12, to record).
Packages: `battle_team` (plan), `battle_host`.
Depends on: 23 (one package at a time).

- Decision 253: *A commander resurrects in storage with his type's default weapon, loaded.*
- Assumed: the weapon he carried still drops where he died (COMBAT-29).

Acceptance criteria:
- A killed commander is in storage with his type's default weapon and a full magazine.
- The weapon he carried lies where he died.

## Issue 25: A unit's AP when it comes onto the field
Rules: COMBAT-02, ECO-07, HQ-33, UNIT-44; decisions 256 and 257 (designer, 2026-12-12, to record), 257 revising decision 110; decision 210.
Packages: `battle_team` (plan, app), `battle_rules`, `battle_host`, `battle_client`.
Depends on: 24 (one package at a time).

- Decision 256: *A bought unit arrives with 10 AP, then recovers as usual (COMBAT-02). The test unit arrives with all its AP (UNIT-44).* A new section's commander is not bought: he arrives with a full pool (decision 210).
- Decision 257: *Deploying a stored unit costs it 10 AP, except the commander, who deploys for nothing.*
- The number goes in `data/battle.yaml`.

Acceptance criteria:
- A bought soldier arrives with 10 AP; a bought test unit with 10,000.
- A stored commander with 0 AP deploys; a stored soldier with 9 AP is refused (`not_enough_ap`).
- The storage panel shows no deployment cost on the commander.

## Issue 26: The toon soldier: team colour, its weapon, running
Rules: Q-SOC-20 and decision 259 (designer, 2026-12-14, to record); decisions 183, 235, 237, 248; `stack/04` (frame budget).
Packages: `battle_team` (plan, data, app, `tool/models`), `battle_backend` (vendored data); `battle_rules`, `battle_host`, `battle_client` if their tests change with the data.
Depends on: none (no wire change).

- Designer, 2026-12-14:
  - Every team's units on foot are drawn with the soldier of the Toon Shooter Game Kit (free, commercial use, no credit asked), in the team's colour, holding the weapon in its slot. The worms and spiders keep only their jeep and their scout.
  - One model holds only the weapons the game uses; the unit shows its own and hides the others. By weapon type: rifle → `AK`, machine_gun → `SMG`, anti_tank and anti_air → `RocketLauncher`, mortar → `GrenadeLauncher`, explosive → `Shovel`; no weapon, an empty hand.
  - A moving unit runs (`Run_Gun`, or `Run` with an empty hand); a standing one plays `Idle` in a loop.
  - The far model holds no weapon and does not move.
  - The commander is drawn 1.5 times as big.
- Decision 259: *The commander is 1.5 times as big as a soldier, and so is his hit volume.* His `hit_box_m` in `data/units.yaml` becomes 0.9 × 0.9 × 2.7 m.
- Assumed:
  - his eyes stay at the top of his hit volume (decisions 235, 248), now 2.7 m: he sees, and shoots, from there, and he is seen from further away;
  - "on foot" is `movement_class: foot`; every other type without an army model (radio, encampment, tank, truck, helicopter, boat) is drawn with the shared vehicle model.

Acceptance criteria:
- Every foot unit of every team is the toon soldier, its uniform in its team's colour; the jeep and the scout of blue and red are still the worm and spider ones.
- Each unit holds the weapon in its slot (`UnitView.weapon`) and no other; a unit that changes weapon shows the new one.
- A near unit runs while it is drawn moving and plays `Idle` in a loop when it stands; far and hidden units never animate.
- The commander is drawn 1.5 times as big as a soldier, near and far, and his hit volume is 0.9 × 0.9 × 2.7 m on the host and in the app.
- The kit's licence and source are recorded beside the other models.

## Issue 27: Unit and section names
Rules: UNIT-45, UNIT-46; decisions 260 and 261 (designer, 2026-12-16), Q-UNIT-34, Q-SOC-21; decision 237.
Packages: `battle_team` (plan, app), `hawkbee_schema`, `battle_backend`, hawkbee `backend/` (a new function).
Depends on: none (no wire change: the names never go through the host).

- Designer, 2026-12-16: *each unit has a random name that the owner can change; each section has a name that the owner can change.*
- The names live in the section's row, beside what it keeps, not in the battle: the host and the protocol do not change, and no host is rebuilt.
  - `bt_sections` gains `name` (the section's, null for the drawn one) and `unit_names` (unit ID → name, only the names the player gave). The rename outlives the battle and the unit's IDs, which a section keeps from battle to battle (UNIT-30).
  - The drawn name is a pure function of the ID: a stable hash of it picks from fixed lists (a person's name for a unit, a call sign for a section). Every device draws the same name, with no column to fill and no migration for the rows already there.
- Every writer of a section row (`Wars.join` creates it; `Wars.end`, `Guilds` and `Names` write only their own columns, `Rows.update`), so a rename, a carry-over and a guild change never undo one another; `SectionRow` carries both columns, and every function that holds it is redeployed in this session.
- A new function `bt_names` renames: the section's player only (the caller's account is the section's), a unit ID of at most 64 characters (a commander's is 42) (the backend does not see the units bought in a running battle, `unit-<n>` on the host; names are kept per section and read only for that section's units, so a name given to another ID is never shown), a name of at most 24 characters once trimmed, with no control character; an empty name gives back the drawn one. Refusals as the other functions give them (`Refused`).
- The app:
  - reads the names of the battle's sections, both teams (the running battle's `teams`), when the battle opens and after its own renames;
  - shows a unit's name above its type wherever it shows a unit, an enemy's included (only units the section sees reach the screen, decision 237), and the section's name where the battle screen shows the player's section (Q-SOC-21);
  - lets the player rename his own units and his section from there, in a dialog. Another player's names, a teammate's or an enemy's, are read only.
- Assumed: Q-UNIT-34.

Acceptance criteria:
- A new section and each of its units show a drawn name at once, the same on two devices; the names of the open test war (`tw-mxqbzrfw`) show without any change to its rows.
- The player renames a unit and his section; the new names show at once, stay after the app restarts, and stay in the war's next battle.
- A teammate and an enemy see the new names when they open the battle; an enemy sees a unit's name only while he sees the unit.
- `bt_names` refuses another player's section, a name of 25 characters once trimmed, a control character, and a unit ID over 64 characters; an empty name gives back the drawn one.
- English and French.

## Issue 29: The HQ in the selected-unit panel and the action bar; its sight
Rules: HQ-09, HQ-10, HQ-14, HQ-50, HQ-51, HQ-52; decisions 177, 237, 248, 262, 263, 264 (designer, 2026-12-17), Q-HQ-17; MAP-49.
Packages: `battle_team` (plan, data, app), `battle_rules`, `battle_host`, `battle_client`, hawkbee `backend/` (vendored copies).
Depends on: M7.28 (the HQ's orders `MoveHq`, `HqHeal`, `TransferHq`).

- Designer, 2026-12-17: *the section which controls the HQ selects it like a unit. The actions the player can perform are in the section's action menu, and the active-unit panel shows the HQ's info. The HQ has sight 30.*
- M7.28 put the HQ's buttons on its row of the Units tab. This issue replaces them with the unit's way: selecting the HQ (a tap on it in the world, or its row in the side panel) makes it the selection; the selected-unit panel shows it (HP, AP, its manager's section) and the action bar holds Move, Heal and Hand over, which go through the unit → action → place flow (M7.17): Move then a place previews the path and its cost (decision 177, `hq.ap_per_m` on the `push` profile) and the confirm sends `MoveHq` with that path; Heal then a unit of the team in range; Hand over opens the sections' list.
- A player who does not manage the HQ selects his own HQ too and sees its card, with no action; an enemy HQ is never selected (it stays a target, decision 247).
- The HQ sees `hq.sight_m` around it for every section of its team (decision 264): the host's fog counts it as an observer of the team, and each section's ground fog lights the ground it sees.

Acceptance criteria:
- The manager taps his HQ in the world or its row and the selected-unit panel shows the HQ with its HP, AP and manager; its action bar offers Move, Heal and Hand over, each with its icon, its cost and the pre-check's reason when it is off; the HQ row of the Units tab has no buttons left.
- Move previews the path and its AP cost, refused beyond the HQ's AP; Heal arms a tap on a unit of the team in `hq.heal_range_m`; Hand over lists the team's sections as M7.28 does.
- Another player of the team sees the HQ's card and no action; a transfer moves the actions to the new manager at once on both phones.
- Every section of the team sees an enemy unit 30 m from the HQ with no unit of its own near it, whoever manages the HQ, and its ground fog lights that ground; the enemy team does not (decision 237).
- English and French; labelled for screen readers.

## Issue 30: The HQ is a unit; units are built by composition
Rules: decision 265 (designer, 2026-12-17), HQ-01 to HQ-52 unchanged, Q-HQ-19, Q-HQ-20; stack decision 7 as amended on 2026-12-17 ("Units: composition, not inheritance").
Packages: `battle_team` (plan, data, app), `battle_rules`, `battle_protocol`, `battle_host`, `battle_client`, `battle_stats` (if it reads the HQ's events), hawkbee `backend/` (vendored copies).
Depends on: M7.29.

- Designer, 2026-12-17: *the HQ is a unit and follows the same patterns as the other units; every category of unit has its specifics, and the HQ has its own rules.* The owner saw the HQ's move fail where a unit's works. The HQ ran on a model of its own at every layer (`HqState` in the team, `HqView` and its own lists on the wire, `hqArrivals` in the client, its own drawing and glide in the app, `'hq-'` IDs decoded in 17 places), so each feature of units had to be built again for it, and the copies drifted: no selection ring on the HQ, its move forgotten after a sign-in, a straight glide through obstacles, the target ring left at its goal.
- The HQ becomes a unit: the unit type `hq` in `data/units.yaml`, a `UnitState` in the host's units, a `UnitView` on the wire, one of the client's and the app's units. Its rules do not change.
- `UnitType` becomes a set of optional components (movement, weapon slot, heal, build, repair, observe, relay, carry, aura, ownership, shared sight, storage place, life). Rules ask for components, never for a category or a type ID.
- The HQ's orders become the unit's: `Move` and `Heal` with the HQ's unit ID; the transfer and the delegation stay orders of the team's manager.

Acceptance criteria:
- No `HqState`, `HqSettings`, `HqView`, `MoveHq`, `HqHeal`, `HqHealed`, `hqs`, `hqsGone` or `hqArrivals` is left. No ID is decoded with `startsWith('hq-')`. No category or type ID is compared outside data loading and validation.
- Every HQ rule keeps its tests, HQ-01 to HQ-52, and they pass through the unit's code: the move (own AP, `push` profile, a unit in the path ends it, a fall kills where it lands), the heal, the sight for every section of the team, its HP and AP for its team only, the manager, the transfer, the elimination, the storage place.
- On the phone, the selected HQ shows the selection ring at its size. A moving HQ glides along its path, and the target ring follows it. After a sign-in during its move, the HQ is drawn as a unit is.
- English and French; labelled for screen readers.

## Issue 31: Firing costs 5 AP, ranges and sight fit the moves, camouflage
Rules: decisions 266 and 267 (designer, 2026-12-17), Q-CBT-45, Q-UNIT-35; MAP-27, MAP-30 to MAP-34, COMBAT-06, COMBAT-11.
Packages: `battle_team` (plan, data, app), `battle_rules`, `battle_host`, `battle_client`, hawkbee `backend/` (vendored copies).
Depends on: M7.30 (camouflage is a component of the unit type it builds).

- Designer, 2026-12-17: *ranges and sight are too high for what moving costs. A basic shot costs 5 AP. A unit that does not want to stay exposed moves toward the enemy's fire, fires 2 or 3 times and retreats, so for 30 AP most goes into moving; basic units such as soldiers do not retreat: one move, the rest firing, with a very short range. Camouflage is a characteristic of a unit, taken off the sight of the enemies, which lets it stay hidden even close.*
- Data: the rifle's shot and range, the units' sight, a camouflage per unit (values of Q-CBT-45 and Q-UNIT-35).
- Rules: the effective vision of an observer toward a unit takes off that unit's camouflage: the effective-vision formula (decision 59, `specs/10-map-and-terrain.md`) gains a term. The host's fog and the client's checks use it.

Acceptance criteria:
- A rifle shot costs 5 AP: a soldier with 30 AP fires 6 times, or moves 10 m and fires 4 times. The rifle does not reach 31 m.
- A soldier sees 30 m. An enemy soldier with 10 m of camouflage is seen at 20 m, not at 21 m, in clear weather on flat grass. A tank, with no camouflage, is seen at 30 m. A unit is never hidden from its own team, and the ground fog does not change.
- A balance sheet (a test or a tool) lists, per unit: the metres it covers for 10 AP on flat grass, the shots of 30 AP with its default weapon, its sight, its range and its camouflage. It is checked in, so the designer reads the ratios after each change.
- English and French where the app shows a value.

## Issue 32: Unit levels from XP, commanders share money and units
Rules: decisions 268, 269 and 270 (designer, 2026-12-21), Q-UNIT-38, Q-ECO-07; UNIT-06, UNIT-47, UNIT-48, ECO-08, ECO-23 to ECO-25.
Packages: `battle_team` (plan, data, app), `battle_rules`, `battle_protocol`, `battle_host`, `battle_client`.
Depends on: decision 268's buy level (done 2026-12-21).

- Designer, 2026-12-21: *a unit gets its own XP the same way as the commander, and special actions have a fixed XP gain (1 XP by default). Sending money and units is done from one commander to another in a 10 m radius. A user long-presses a teammate unit to see its name and level; if it is a commander in the 10 m radius, a button opens the share menu, which sends money and units. The sender pays 10 w€ per level of the unit he sends. Stored units need room in the receiver's storage, active units room for them on his field.*

Acceptance criteria:
- A unit's level grows with the XP it earns, on the commander's level table; the selected-unit panel shows it, and a teammate sees it.
- A build, repair, heal, observation or push earns 1 XP (data), the section taking its share.
- A long press on a teammate's unit selects it: the panel shows its name and level and no order. For a commander within 10 m of the player's own, a button opens the share menu.
- The share menu sends money (ECO-08) and units: each unit with its fee, 10 w€ per level. The host refuses a send without the money, out of 10 m, without the receiver's room or level; a refused send costs nothing.
- English and French.


## Issue 33: A unit's stats, from its name
Rules: decisions 237, 260, 267, 268, 269; UNIT-45, UNIT-48, MAP-51.
Packages: `battle_team` (app).
Depends on: none (no wire change).

- Designer, 2026-12-22 (ticket "mvp battle team"): *press or click a unit's name to get a display of its stats.*
- Assumed: the name is a button wherever it titles a selected unit (the unit card, the teammate card, the phone's panel). The stats sheet shows what the section knows and nothing more (decision 237): for its own unit, what the host sent of it (HP, AP and their maxima, sight, camouflage, level and XP, its weapon and rounds) beside its type's values; for a teammate's unit, what the teammate card already knows (type, level) and its type's values. A type's values come from the bundled `plan/data` through `battle_rules`, never from a copy: hit points, AP and their recovery, speed by terrain, sight, camouflage, buy level, weapon slots with each weapon's range, damage and AP cost.

Acceptance criteria:
- A tap or a click on the selected unit's name opens its stats; a tap outside, the close button or Escape closes it; the rename button still renames.
- Own unit: the host's values, and its type's beside them where they differ (a unit with skills). Teammate's unit: its type's values and its level only, nothing of its HP or AP.
- No value written in the app: each comes from the view or from the bundled data.
- English and French; phone (sheet) and desktop (dialog).

## Issue 34: Stronger ground colours
Rules: none (look only); `stack/04` (frame budget unchanged).
Packages: `battle_team` (app).
Depends on: none.

- Designer, 2026-12-22 (ticket "mvp battle team"): *more colour contrast: the colours are too pastel, which is not good for a battle game.* Asked which parts: *the map ground.*
- Assumed: the ground's terrain colours only (`terrainColors`): grass, forest floor, sand, mud, rock, road, town street, mountain, river, lake. Units, team colours, buildings and the interface keep theirs. The fog's tint and the weather's haze are tuned again only if the new colours lose their contrast under them.

Acceptance criteria:
- Every terrain colour is more saturated than today's, and each pair of terrains that meet on a map (grass and forest, grass and road, road and town street, grass and river, river and lake, rock and mountain) stands further apart than today (OKLab distance, tested).
- Under the fog's shade, and in rain, fog and snow, the pairs still stand apart.
- A picture before and after on `mesnil_au_grain` and on a town of `la_trinite`, for the designer.

## Issue 35: Roads, bridges and rivers drawn on the diagonal
Rules: none (look only; the cells stay what they are for every rule: MAP-50, movement, sight); `stack/04`.
Packages: `battle_team` (app).
Depends on: Issue 34 (same ground files).

- Designer, 2026-12-22 (ticket "mvp battle team"): *draw diagonals for roads, bridges and rivers, with ground for some portions of a cell when necessary: many things appear as stairs on the map, which is not good for the player and not realistic at all.*
- Assumed:
  - Where two terrains meet in a stair, the boundary is drawn on the diagonal: a cell's corner is cut, from the middle of one side to the middle of the next, when its two neighbours on those sides agree on another terrain. The road cell at the outer corner of a step loses that corner to the ground, the ground cell in the step's notch takes that corner of road, and the boundary becomes one straight line at 45°.
  - Where two diagonal cells of a road (or a river) touch only by a corner, the road joins them: water first, then road, then town street, over every other terrain.
  - A bridge is drawn as one straight deck along its crossing, as wide as its road, instead of one block per cell.
  - It is a drawing only: a unit on the ground part of a road cell moves on road, as before.

Acceptance criteria:
- A road, a river or a lake shore at 45° shows a straight edge instead of stairs; at other angles, straight runs joined at 45° instead of single-cell steps.
- A road one cell wide on the diagonal is drawn as one continuous band.
- A bridge across a river at an angle is one straight deck over its cells.
- The same drawing near and far; frame time on `la_trinite` within 5 % of before.
- Pictures before and after, for the designer.

## Issue 36: Buildings from the Toon Shooter kit, relics as statues
Rules: RELIC-01 (huge statues of the gods of war); decision 237; `stack/04` (frame budget).
Packages: `battle_team` (app, `tool/models`, `assets_src`).
Depends on: Issue 35 (same building and bridge files).

- Designer, 2026-12-22 (ticket "mvp battle team"): *3D drawing of buildings and relics; the inbox holds elements to achieve this* (the Toon Shooter Game Kit, Quaternius, CC0, already the source of the toon soldier). For the relics, the kit has no statue: *find a CC0 statue* and propose it to the designer before using it.
- Assumed:
  - A building whose outline fits one of the kit's buildings (`Structure_1` to `_4`, `Container_Long`, `Container_Small`), turned along the outline's long side and scaled by at most a third, is drawn with it; the kit's model is picked by the building's seed, so the same building always gets the same.
  - A building too large for any (the blocks of a town) keeps its mesh made in code, in the kit's colours, with kit pieces on its roof (water tank, pipes).
  - A relic is the statue the designer picks, about 12 m tall as the pillar was, on a plinth in its owner's colour (white for nobody's).
  - Only the drawing changes: a building's cells, hit points and sight blocking stay the map's.

Acceptance criteria:
- On `la_trinite` and `mesnil_au_grain`, buildings are the kit's models where they fit and the kit-coloured blocks elsewhere; a destroyed building disappears as before.
- Each relic is the chosen statue, its plinth in its owner's colour, changing when it is captured.
- Near and far models within the budgets of `tool/models/inspect.mjs`; frame time on `la_trinite` measured before and after.
- Every model's source and licence in `assets/3d_models/SOURCES.md`.

## Issue 37: The HQ starts at a random place of its team's starting area
Rules: decision 271, Q-HQ-23; HQ-01, MAP-03, RELIC-02.
Packages: `battle_team` (plan, data), `battle_rules` (the setting), `battle_map`, `battle_host`.
Depends on: none.

- Designer, 2026-12-22 (ticket "mvp battle team"): *more random HQ positions at the start of a map: a random point in an area which is not a circle but more a rectangle along a side of the map, up to 4 teams, one side each; a circle area for more than 4 teams.* Then: *a tenth of the map deep and all the side length.*
- Decision 271 and Q-HQ-23 say what is assumed of the area and of a valid place.

Acceptance criteria:
- Two battles on `mesnil_au_grain` with different seeds start their HQs at different places, each in its team's band (west and east), on a valid place; the same seed starts them at the same places.
- With 3 and 4 teams, each team takes its own side; with 5 teams (`saint_lo`), each HQ is in the circle around its starting point.
- From each HQ's place a pushed relic reaches every relic.
- A battle restored from its snapshot or its log keeps its HQs where they started.
- After `hq_start.tries` invalid draws, the HQ takes the map's starting point.

## Issue 38: The Voiteur map, 10 × 10 km on 1 × 1 km
Rules: decision 272, Q-MAP-32; MAP-02, MAP-03, MAP-52; stack decision 5 (authoring).
Packages: `battle_map` (import, the new map), `battle_team` (app: the bundled map), the hosts' compose files.
Depends on: Issue 37 (both change `battle_map`).

- Designer, 2026-12-22 (ticket "mvp battle team"): *take the map centred on Voiteur, 10 × 10 km, and divide everything by 10 to make a 1 × 1 km map of it.* Asked about heights and widths: *real road and river widths*; then, for the heights: *divide by 3.*
- Q-MAP-32 says what is assumed of the rest.

Acceptance criteria:
- An import file takes a shrink factor: the area fetched is the map's times the factor, every position on the ground is divided by it, heights are divided by their own factor (3 for Voiteur), and roads and rivers keep their real width in the map's metres.
- `voiteur` is 500 × 500 cells of 2 m, centred on the village of Voiteur, its heights a third of the real ones, with its starting points for two teams checked by `check_starts`.
- Its section of `maps/README.md` gives its area, its data dates, its heights (lowest, highest) and what the ground left (where pushed relics cannot go).
- The app bundles it and a battle runs on it.

## Issue 39: Relics hide in the fog of war
Rules: RELIC-30, MAP-49; decision 274 (designer, 2026-12-27), revising decision 232; Q-REL-22; RELIC-10, RELIC-16, UNIT-34, UNIT-36; decisions 237, 246.
Packages: `battle_team` (plan, app), `battle_protocol`, `battle_host`, `battle_client`.
Depends on: none.

- Designer, 2026-12-27: *Relics are not visible if in the fog of war, players have to explore the map and find the relics.*
- Q-REL-22 says what is assumed of what shows a relic, what stays known, the orders and the battle log.
- An update says which relics went out of sight, as it does for units: the wire changes.

Acceptance criteria:
- A section is sent a relic, whole, when one of its units, its team's HQ or a scout reporting through a radio comes to see the ground it stands on, and is told it is gone when none does any more; its allies' units do not show it.
- The whole view of a section, after a sign-in or a resync, holds only the relics it sees.
- A relic pushed out of every unit's sight is gone; one pushed into sight appears.
- The victory countdown and the relic alert still reach every section they did.
- The battle log shows an event of a relic only to the sections Q-REL-22 names.
- The app draws, lists and counts only the relics in sight (decision 237 test); the status strip says so.
- The AI player's view lists the relics in sight and tells it to explore for the others.
- The wire format changes: the hosts and the app are rebuilt together.

## Issue 40: What is around a unit, in words
Rules: decision 275 (designer, 2027-01-01); Q-GEN-03; decisions 3, 236, 237, 245; COMBAT-06, MAP-50; Issue 17.
Packages: `battle_client`, `battle_team`.
Depends on: 17.

- Designer, 2027-01-01: *help the blind people, and add coordinates in the description with directions.*
- A button of the selected unit, in the panel and in the phone's display, opens a list: each enemy, relic and friend in sight with its distance, its direction and its coordinates. A line opens the place menu of Issue 17 at that place.
- Two fields take the coordinates of any other place, for a player who cannot point at the ground.
- "Go towards it": the move as near to the place as the unit's AP pay for, when it cannot go the whole way.
- A screen reader says the cost of a previewed move as the preview comes.
- The battle log has a button that copies all its lines, those the filter keeps, without a drag or a long press.
- Left for later: a text alert when a unit is hit out of view; a setting for the text size and the contrast; a mark of the team other than its colour; a trial with blind players.

Acceptance criteria:
- From the list alone, with the keyboard alone, a unit fires at an enemy, and goes towards a relic its AP do not reach.
- The list holds nothing the section does not see (decision 237 test), and follows the battle while it is open.
- Each line is one button a screen reader reads whole; the parts of the list are headings.
- English and French; phone and desktop; text at twice its size.

---

Parallel: Issue 2 (packages only) runs beside Issue 1; 3 after 1; 4, 6, 8, 10, 11 and 12 after their dependencies in the order above; 5 after 4; 7 after 6; 9 after 4; 13 after 9, on the designer's devices. 15, 16 and 17 in that order; 18 after 17; 19 and 20 after 18; 21 after 19. 22, 23, 24 and 25 in that order, then one rebuild of the hosts and the app. 26 runs alone. 27 runs alone. 29 runs after M7.28. 30 runs after 29, 31 after 30; the hosts and the app are rebuilt after each. 33 runs alone; 34, 35 and 36 in that order (the same ground and building files); 37 then 38 (both change `battle_map`), beside the app's. 39 runs alone. 40 runs alone. M6 Issue 8 (the network load test, P-04) is still open and independent. Two sessions of one package rebase on `main` before opening their PR.
