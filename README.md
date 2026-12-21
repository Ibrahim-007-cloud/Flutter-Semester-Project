# PIXEL BLADES

A complete 2D pixel-art side-view fighting game built with **Flutter + Flame + Firebase**
on top of the existing assets in this repository.

Two fighters face off on a Tiled arena: **Knight**, **Skeleton** and **Warrior**.
Play locally against a CPU opponent on either stage, or fight a random online
opponent with a host-authoritative simulation. Accounts, profiles and win/loss
records are stored in Firebase and all stat changes go through trusted Cloud
Functions.

![flow](https://img.shields.io/badge/flow-Login%20→%20Menu%20→%20Character%20Select%20→%20Match%20→%20Result-informational)

---

## Controls

| Action | Desktop | Mobile (touch) |
| --- | --- | --- |
| Move left / right | `A` / `D` or `←` / `→` | ◀ / ▶ buttons |
| Jump | `Space` | JUMP button |
| Attack | `J` | ATK button |
| Pause (offline only) | `P` or `Esc` | Pause button in the HUD |
| Back / leave | `Esc` (while paused) or system back | System back |

* Online matches cannot be paused for one player only; leaving mid-round is a
  forfeit and is confirmed first.
* Offline rematch starts a fresh round with the same fighters, stage and
  difficulty. Online rematch requires both players to vote and picks a new
  random stage.

---

## What is in the game

* **Auth** – Email/password login and create-account with validation, readable
  errors, loading states and logout. Passwords are handled only by Firebase
  Authentication, never stored in Firestore.
* **Profile** – `users/{uid}` holds `uid`, `username`, `email`, `createdAt`,
  `matchesPlayed`, `matchesWon`, `matchesLost`. Clients may only edit their own
  username; stats are read-only to clients.
* **Main menu** – Play Offline, Play Online, Character Selection, Profile,
  Logout, with a live animated preview of the selected fighter.
* **Character selection** – Three fighters with an animated idle preview that
  runs in its own Flame preview game, independent of gameplay. The choice is
  kept in memory (`AppSession.selectedCharacter`).
* **Offline setup** – Choose your fighter, the CPU fighter, `level1`/`level2`
  and Easy/Medium/Hard difficulty.
* **Offline match** – Local P1 vs. `BotController` (P2). Pause menu, countdown,
  KO/dead animation, result panel with report status, rematch and menu return.
* **Online matchmaking** – Random opponent only (no friends, rooms or invite
  codes). Queue documents in `matchmaking/{uid}`; pairing happens in a
  Firestore transaction and is safe against double-matching.
* **Online match** – Host owns the authoritative simulation and writes 20 Hz
  snapshots plus the match result; guest sends input counters and renders host
  snapshots. Includes ready handshake, countdown, disconnect/forfeit handling,
  rematch voting on a new random stage, and honest handling of host/guest
  leaving.
* **Statistics** – Offline rounds create immutable `matchReports/{id}` docs and
  online finishes trigger `matches/{id}` updates. Cloud Functions apply the
  changes to `users/{uid}` exactly once and record a `statLedger` entry with the
  date, mode, stage, characters, finish reason and result.

---

## Asset audit (reused as-is)

All character sprites live in `assets/images/`, Tiled maps and tilesets in
`assets/tiles/`. Frame counts are derived from the file names and verified
against the real image dimensions in `test/simulation_test.dart`.

| Fighter | Idle | Run | Jump | Attack | Hit | Dead |
| --- | --- | --- | --- | --- | --- | --- |
| Knight | `knight_idle10.png` | `knight_run10.png` | `knight_firstJump3.png` → `knight_secondJump2.png` (one 5-frame sequence) | `knight_attack6.png` (single attack) | `knight_hit1.png` (single held frame) | `knight_dead10.png` |
| Skeleton | `skeleton_idle11.png` | `skeleton_walk13.png` | **no jump sheet** → idle loop used | `skeleton_attack18.png` | `skeleton_hit8.png` | `skeleton_dead15.png` |
| Warrior | `warrior_idle6.png` | `warrior_run6.png` | `warrior_jump6.png` | `warrior_attack6.png` + alternating `warrior_secondattack6.png` (13 dmg, 0.62 s cooldown) | **no hit sheet** → `warrior_slide6.png` | **no dead sheet** → `warrior_slide6.png` |

Other asset notes:

* Knight has no separate walk sheet; its run sheet (`knight_run10.png`) is the
  walk/run cycle used in-game. Skeleton uses `skeleton_walk13.png` as its run
  cycle.
* No sprite is stretched: every sheet is drawn at a consistent nearest-neighbor
  scale (`CharacterDefinition.baseScale` × arena scale), with per-action anchor
  and foot alignment; facing is mirrored by flipping `scale.x`.
* Idle and run loop continuously; all attacks, hits, dead animations and the
  Warrior jump play once. Knight's jump plays `firstJump3` then `secondJump2`
  as one one-shot sequence. Skeleton has no jump sheet, so its looping idle
  sheet is used while airborne.
* `level1.tmx` uses 16 px tiles (960×480, ground at y = 432).
  `level2.tmx` uses 32 px tiles (1920×960, ground at y = 864). Both use the
  Tiled tilesets in `assets/tiles/` and are loaded through `flame_tiled`.
* The camera fits the whole arena into the window each frame, so both levels
  work on desktop and mobile without cropping the fighting plane.

---

## Project structure

```
lib/
  main.dart                 Firebase bootstrap; shows a readable error screen on failure
  app.dart                  MaterialApp + AuthGate + startup error screen
  firebase_options.dart     Existing FlutterFire options (tekken-260cb)
  core/                     Theme, pixel UI widgets, formatters, error text, session
  data/                     Character definitions (sheets, stats, hitboxes) & level definitions
  models/                   UserProfile, OnlineMatch, QueueEntry, PresenceState
  services/                 Auth, profile, matchmaking, online match, offline stats
  game/
    simulation/             Deterministic gameplay (fighter state machine, combat, match, bot)
    input/                  Keyboard/touch input state
    rendering/              Flame games: CharacterPreviewGame, ArenaGame, FighterComponent…
  widgets/                  HUD, overlays, touch controls, character preview
  screens/                  Auth, main menu, character select, profile, offline/online play
functions/
  index.js                  Trusted Cloud Functions (online finish + offline report)
  package.json
firestore.rules             Firestore security rules
firestore.indexes.json      Composite index for matchmaking
firebase.json               Firestore, Functions and the existing FlutterFire config
test/
  simulation_test.dart      Asset verification, movement, combat, bot tests
  logic_test.dart           Validators, formatters, results, input, models, config contract
  widget_test.dart          Startup error screen, HUD, overlays, banners, buttons
FIREBASE_SETUP.md           One-time Firebase console steps and deployment commands
```

The simulation layer (`lib/game/simulation/`) is pure Dart with no Flutter or
Firebase imports, so gameplay can be tested headlessly and reused if the
authoritative simulation is moved to a server later.

---

## Offline play

* Offline is P1 (you) vs. `BotController` (P2). Bots of every difficulty
  approach, attack when in range, respect cooldowns, occasionally jump and
  react to being hit.
* Health bars, round indicator, KO handling, hitstun/knockback, invulnerability
  frames, hitbox-only damage, body separation and arena bounds are shared with
  online play through `MatchSimulation`.
* Each finished round creates one immutable `matchReports/{reportId}` document
  (ID = `<uid>_<sessionId>_r<round>`). The result panel shows whether the report
  is still sending, saved, or failed with a **Retry save** button. The Cloud
  Function `onOfflineReportCreated` applies it to the profile once.

## Online play — architecture & guarantees

**Random matchmaking** (`MatchmakingService` + `MatchmakingScreen`)

1. Entering online play writes `matchmaking/{uid}` with `status: 'searching'`,
   the username, the chosen fighter and `joinedAt`/`updatedAt` server
   timestamps. While searching, the client refreshes `updatedAt` and calls
   `tryMatch` periodically.
2. `tryMatch` reads own entry, queries fresh searching candidates
   (`status == 'searching'`, `updatedAt >= now - 45s`, ordered by `updatedAt`)
   and pairs with one inside a transaction that re-reads both queue documents.
   The transaction creates `matches/{matchId}` and marks both queue entries
   `matched`. If either entry was cancelled, refreshed, stale or claimed by
   another transaction, it returns null and the client retries.
3. The earlier-queued player becomes host / P1 (`playerUids[0]`); the player
   running the pairing transaction is guest / P2 (`playerUids[1]`).
4. Cancelling or leaving the search deletes the queue entry. Stale entries age
   out after 45 seconds.

**In-match sync** (`OnlineGameScreen` + `OnlineMatchService`)

* `matches/{matchId}` — shared control document: `playerUids`, `players`
  (username + character), `levelId`, `round`, `status` (`ready` / `finished` /
  `abandoned`), result fields.
* `matches/{matchId}/presence/{uid}` — each client writes only its own document:
  `ready`, `left`, `rematchRound`, `input` counters (`move`, `jumpSeq`,
  `attackSeq`) and a heartbeat `lastSeen`. The host feeds the guest's input
  into its simulation; the guest sends input when it changes and heartbeats
  every 2 s.
* `matches/{matchId}/state/current` — host-only snapshot at ~20 Hz:
  round, sequence, elapsed time, both fighter snapshots (position, facing,
  health, state, animation token, state time, grounded), finished flag, winner,
  finish reason and countdown value. The guest smooths positions in
  `FighterComponent` and plays the same animations.
* **Ready handshake** — both clients load the arena (`arenaReady`), write their
  presence as ready for the current round, then the host starts the 3-2-1
  countdown once the guest is ready, fresh and on the same round. The guest
  sees a "Waiting for opponent" panel until snapshots arrive.
* **Finishing a round** — the host detects KO/draw in its simulation, publishes
  the final snapshot and writes `status: 'finished'` with winner/loser/reason.
  The guest receives either the final snapshot or the document result, plays
  the dead animation, then shows the single result panel.
* **Leaving / disconnects**
  * Guest leaves mid-round → host sees `left` (or 15 s without a fresh
    presence heartbeat), forces a forfeit win for itself and finishes the doc
    with reason `opponent_left` / `opponent_disconnected`.
  * Host leaves mid-round → host writes itself as the loser first, then marks
    presence left. The guest can claim the win through the rules only while the
    doc is still `ready`; if the host's finish already landed, the guest
    re-reads the doc and shows the recorded result.
  * Guest leaves while waiting for the countdown → host abandons the match
    (`status: 'abandoned'`, no stats).
  * Opponent never joins / never becomes ready within 25 s → waiting is
    cancelled locally and the match is abandoned.
  * Both clients show a single "Match cancelled" panel explaining the exit.
* **Rematch** — after a finished round each player can vote Rematch, which
  raises `rematchRound` in their presence. The host starts the next round when
  both have voted for `round + 1` and both are still present: it picks a random
  stage and writes `round + 1`, the new `levelId` and `status: 'ready'` to the
  match doc. Both clients reload the arena from the doc change and repeat the
  ready handshake. If the opponent left, Rematch is disabled and explained.
* **No pause online** — the pause menu and `P` key only exist offline; leaving
  online is a confirmed forfeit/cancel.

### Honest authority & anti-cheat limits

* The host's client is authoritative for combat: it runs `MatchSimulation`
  and writes snapshots, finish results and rematch transitions. The guest can
  only write its own presence and claim victory on host disconnect while the
  round is unfinished. Firestore rules enforce that split.
* This means a modified host client could still fabricate its own combat result
  (e.g. a false KO) or biased snapshots. That is inherent to host-authoritative
  peer-hosted play and is **not** solvable with rules alone.
* Offline results are reported by the client (offline play cannot be observed
  by a server). The backend validates the report's shape and applies it
  exactly once, but a cheater could submit fabricated offline wins. Offline
  accounting is therefore cosmetic/honor-based.
* **Path to server-authoritative play:** `MatchSimulation` is already pure
  Dart and deterministic (`lib/game/simulation/`), all guest input already
  lives in `presence/{uid}.input`, and all host output already lives in
  `state/current`. Moving the tick loop into a Cloud Function (or dedicated
  game server) that reads presence input and writes `state/current` requires no
  UI change; the rules would then simply reject client writes to
  `state/current` and to match results, and the guest claim path could be
  removed.
* Legal/platform note: this is a demo/learning project. Check rights to the
  assets and add server-side matchmaking protections (App Check, rate limits)
  before any public release.

---

## Getting started

1. Install Flutter (project used Flutter 3.50.3 / Dart 3.14.3) and run
   `flutter pub get`.
2. Complete the one-time Firebase configuration in
   [FIREBASE_SETUP.md](FIREBASE_SETUP.md) (enable Email/Password auth, create
   Firestore, deploy rules/indexes/functions).
3. Run the app:

   ```bash
   flutter run -d chrome      # web
   flutter run -d windows     # desktop
   flutter run                # connected Android/iOS device
   ```

   Firebase options are configured for Android, iOS, macOS, web and Windows.
   Linux is not configured and shows a readable startup error screen instead of
   crashing.

### Verification

```bash
flutter analyze          # no issues
flutter test             # 48 tests: assets, simulation, bot, models, widgets, backend config
node --check functions/index.js
```

---

## Firebase backend summary

* `firestore.rules` — owner-only profiles with immutable stats; queue entries
  writable only by their owner except for pairing updates; match documents
  host-controlled with a narrowly scoped guest disconnect claim; presence
  one-document-per-player; host-only state snapshots; create-only offline
  reports; backend-only ledger; default deny.
* `firestore.indexes.json` — composite index on `matchmaking`:
  `status ASC, updatedAt ASC`.
* `functions/index.js` (Node 20, `firebase-functions` v2, Admin SDK):
  * `onOnlineMatchFinished` — on `matches/{matchId}` becoming `finished`,
    applies the win/loss/draw to both players and writes
    `statLedger/match_<matchId>_r<round>` with date, level, characters,
    finish reason and result.
  * `onOfflineReportCreated` — on `matchReports/{reportId}`, validates the
    report, applies win/loss/draw to the reporter and writes
    `statLedger/report_<reportId>`, marking the report `processed: true`.

See [FIREBASE_SETUP.md](FIREBASE_SETUP.md) for the console checklist, deploy
commands and security-rule details.
