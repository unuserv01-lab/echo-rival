# ECHO//RIVAL — Game Design Document (GDD)

**Version:** 1.0 — LOCKED (Design swarm, 1 Dec 2026)
**Hackathon:** Cloud9 x JetBrains "Sky's The Limit" (Devpost) — **Category 3: Event Mini Game**
**Tagline:** *"Your greatest opponent is your own intelligence."*
**Engine:** Godot 4.7.2 (GDScript), 2D — **verified runnable headless on this VM, see §12**
**Platform:** HTML5/web export — playable in a browser from a link (judges + phone-only user)
**Submission language:** English. All in-game text, repo, and video in English.
**Deadline:** 12 Jan 2027 11:00 PST = **13 Jan 2027 02:00 WIB**

---

## 1. High Concept

A 2D arena duel against **ECHO**, an AI opponent that **records the player's action
patterns and adapts to exploit them**. The more the player wins with the same
strategy, the easier ECHO exploits that habit. The final boss is **MIRROR** — a copy
of the player's own behavior, built from everything ECHO recorded. To win, the player
must do the one thing the AI cannot predict: **change**.

- **Simple to play:** move, slash, dash. One button each.
- **Deeper system = creepier:** ECHO visibly learns. Every adaptation is announced
  on screen ("ECHO NOTICED YOU ALWAYS ATTACK FROM THE LEFT"), so a crowd watching
  at a booth can see the AI learning in real time.
- **Booth game:** rounds last ~60 seconds; high score; instant restart; watchable.

## 2. Core Loop

```
TITLE → ROUND (60s duel vs ECHO) → INTERMISSION ("WHAT ECHO LEARNED", 8s)
  → next ROUND … → ROUND 5: MIRROR boss → VICTORY / GAME OVER
  → HIGH SCORE → RESTART (one key / one tap)
```

- One run = 5 rounds: 4 × 60 s + 90 s (Round 5) + 4 × 8 s intermissions = 362 s ≈ 6 minutes total. A single round is a complete, watchable demo.
- **Win a round:** reduce ECHO's HP to 0, **or** have more HP than ECHO when the 60 s
  timer expires.
- **Lose a round:** player's HP reaches 0 → run ends immediately (GAME OVER screen,
  score kept, high score saved, instant restart).
- **HP does not carry over between rounds:** player HP refills to 100 at each round
  start (keeps rounds independent and booth-friendly); ECHO HP is always 100/150
  at round start.
- **Win the run:** defeat MIRROR in Round 5 → VICTORY screen + final score.

## 3. Controls

Must work identically with **keyboard** and with **mouse/touch** (browser demo).

| Action | Keyboard | Mouse | Touch |
|---|---|---|---|
| Move | WASD / Arrow keys | — (hold left button = move toward cursor) | Left virtual joystick |
| Slash (melee attack) | J or Z | Left click (slashes toward cursor) | SLASH button (right side) |
| Dash (dodge, i-frames) | K, X, or Space | Right click (dashes toward cursor) | DASH button (right side) |
| Pause | P or Esc | Pause button (HUD) | Pause button (HUD) |
| Restart / confirm | R / Enter | Click button | Tap button |

- **No other inputs exist.** No combos, no inventory, no second weapon. Scope lock.
- Input is read through one `InputManager` (see MODULES.md) so keyboard/mouse/touch
  all feed the same action events — the pattern recorder never knows which device
  was used.

## 4. Combat Numbers (locked)

| Stat | Player | ECHO (Rounds 1–4) | MIRROR (Round 5) |
|---|---|---|---|
| HP | 100 | 100 | 150 |
| Move speed | 260 px/s | 240 px/s (R1–R2), 250 px/s (R3), 260 px/s (R4) | 260 px/s (flat — MIRROR speed never scales with the player's aggression) |
| Slash damage | 8 | 8 | 10 |
| Slash range / arc | 90 px / 90° | 90 px / 90° | 90 px / 90° |
| Slash cooldown | 0.35 s | 0.45 s | 0.40 s |
| Dash distance / cooldown | 140 px / 1.2 s | 140 px / 1.5 s | 140 px / 1.2 s |
| Dash i-frames | 0.18 s | 0.18 s | 0.18 s |
| Counter slash (LURE) | — | 18 | 18 |
| Trap mine damage | — | 12 + 0.8 s slow | 12 + 0.8 s slow |
| Parry stagger | — | 0.8 s | 0.8 s |

- Damage numbers float above the hit target. Hit-stop: 60 ms freeze on a landed slash.
- Player and ECHO have identical base kits. The AI wins by **information**, not stats.

## 5. Arena

- **Size:** 1280 × 720 logical viewport, top-down, fixed camera (no scrolling).
- **Bounds:** a single rectangular arena with a neon border. No exits, no doors.
- **Cover:** 4 identical pillars (80 × 80 px) placed symmetrically, one per quadrant.
  Pillars block movement and slashes; they do **not** block the pattern recorder.
- **Zones:** the arena is divided into a 3 × 3 grid for recording only (see §7).
  The grid is invisible in normal play; PROOF MODE (§10) can show it.
- **Center mark:** a small circle at arena center (visual anchor for the LURE).
- Art: flat dark background `#0A0E1A`, faint grid lines, neon outlines. All shapes
  drawn in-engine (Polygon2D / Line2D). **Zero external art assets.**

## 6. Round Structure & Difficulty Progression

| Round | ECHO behavior | Adaptations armed (max) | Notes |
|---|---|---|---|
| 1 | "Naive" — approaches, slashes, dashes away at random. Records everything, adapts to nothing. | 0 | Tutorializes by doing: first telegraph appears here. |
| 2 | Base AI + 1 adaptation | 1 | First "ECHO NOTICED…" moment. |
| 3 | Base AI + 2 adaptations, +10 speed | 2 | |
| 4 | Base AI + 3 adaptations, +20 speed | 3 | Hardest normal round. |
| 5 | **MIRROR boss** (see §9), 90 s timer, HP 150 | All learned habits baked in | Final boss. |

- **Intermission (8 s, skippable):** "WHAT ECHO LEARNED" panel lists every habit
  detected this run, which adaptations are now armed, and the counter-play hint
  for each ("To beat SIDE SNARE: attack from the other side."). This panel is the
  demo-proof centerpiece — a judge who skips gameplay still sees the learning.
- **Round timer:** 60 s (90 s for Round 5). Timer bar + numeric countdown in HUD.
- **HP does not carry over between rounds.** Player HP refills to 100 at each round
  start (keeps rounds independent and booth-friendly); ECHO HP is always 100/150
  at round start.

## 7. Pattern Recording — EXACT Mechanism

This is the heart of the game. Every number below is locked; a verifier must be
able to reproduce each metric from the event log.

### 7.1 What is recorded

Every player action produces one **event** (a Dictionary) pushed to the recorder:

| Event | Fields recorded |
|---|---|
| `ATTACK` | `t` (round time), `side` (LEFT/RIGHT/ABOVE/BELOW — player's position relative to ECHO at attack moment), `range_px` (distance to ECHO), `hit` (bool) |
| `DODGE` | `t`, `telegraph_active` (bool — was any telegraph on screen at dodge time), `reaction_ms` (ms since the **most recent** telegraph appeared; −1 if no telegraph was active), `direction` |
| `MOVE_SAMPLE` | every 0.5 s: `zone` (3×3 grid cell), `moving_toward_echo` (bool) |
| `DAMAGE_TAKEN` | `t`, `source` (SLASH / TRAP / COUNTER) |
| `STAGGER` | `t`, `source` (PARRY — recorded separately because a parry deals 0 damage) |
| `ROUND_END` | round number, HP remaining, score gained |

- The recorder stores **only the player's** actions. ECHO's actions are not recorded
  (ECHO is the reader, not the subject).
- Storage: a **ring buffer of the last 240 events** + per-round aggregate counters.
  240 events ≈ 2–3 rounds of dense play; older events are dropped, never saved to disk.
- **Nothing is sent anywhere.** All recording is local, in-memory, per run. No network,
  no accounts, no persistence of behavior between runs (except the high score).

### 7.2 Decay

Event weight decays **per round**, not per second (deterministic and testable):

```
weight(event) = 0.5 ^ (current_round - event_round)
```

- Events from the current round weigh 1.0; previous round 0.5; two rounds ago 0.25.
- Events older than 3 rounds weigh < 0.13 and are effectively forgotten (and are
  dropped from the 240-event buffer anyway).
- A habit must be **re-earned** if the player changes behavior: an adaptation
  **disarms when its metric stays continuously below (threshold − 0.10) for 10 s**
  (checked on the 0.5 s tick; the timer resets the instant the metric rises back
  above that line). E.g. SIDE SNARE disarms after 10 continuous seconds of
  `side_bias < 0.60`.

### 7.3 Habit metrics (computed from weighted events, every 0.5 s)

| Metric | Definition | Range |
|---|---|---|
| `side_bias` | Weighted share of ATTACKs from the dominant side (max over LEFT/RIGHT/ABOVE/BELOW) | 0.25–1.0 |
| `dominant_side` | The side with the largest weighted ATTACK share | enum |
| `telegraph_dodge_rate` | Weighted share of DODGEs with `telegraph_active == true` **and** `reaction_ms` in [0, 200]. A dodge 250 ms after a telegraph appeared does **not** count; a dodge with no telegraph active does not count. | 0–1 |
| `aggression_index` | **Rolling 10 s window** (wall-clock, recomputed every 0.5 s): `(ATTACKs in the last 10 s) + 0.5 × (share of MOVE_SAMPLEs in the last 10 s with moving_toward_echo == true)`. The per-round decay (§7.2) does **not** apply inside this window — the window is always the last 10 s of play. | 0–~10 |
| `rhythm_cv` | Coefficient of variation (stddev / mean) of the inter-ATTACK intervals of the **last 12 ATTACKs, all within the current round** (intervals crossing a round boundary are discarded). Computed only when 12 same-round ATTACKs exist. | 0–~1 |
| `retreat_share` | Weighted share of MOVE_SAMPLEs in the player's own half while ECHO is > 300 px away | 0–1 |

- Metrics are **only computed when the sample minimum is met** (see §8 thresholds);
  before that, the metric reads "INSUFFICIENT DATA" and no adaptation can trigger.

## 8. Adaptation Rules — EXACT, Named, Testable

Four adaptations. Each has: **trigger (threshold + minimum samples), observable
behavior change, on-screen announcement, and counter-play.** All four can be
demonstrated in under 60 seconds of deliberate play each (see §10 verification).

### 8.0 The Telegraph System (shared by A2 and MIRROR — build this first)

A **telegraph** is a visible wind-up before ECHO's heavy slash. It is the only
mechanic A2 and MIRROR depend on, so it is specified before them.

- **Real telegraph:** red cone/line from ECHO toward the player, wind-up **0.6 s**,
  then ECHO commits a heavy slash (12 damage, range 110 px). Only **one telegraph
  can be active at a time** — a new one never overlaps an active one.
- **Cadence:** when ECHO is within 220 px of the player and not retreating, it
  starts a real telegraph every **4–6 s** (random in that range). Round 1 already
  uses real telegraphs (so the player learns the red = danger rule before fakes exist).
- **Fake telegraph (A2 only):** amber, wind-up **0.45 s**, then **nothing happens**
  (no slash). Visually distinct: amber vs red, and 0.15 s shorter.
- Telegraphs are **visual only** — pillars do not block them, and they never pass
  through pillars as a mechanic (they are drawn on top of the arena).

### A1 — SIDE SNARE ("ECHO NOTICED YOU ALWAYS ATTACK FROM THE LEFT")

- **Trigger:** `side_bias ≥ 0.70` over **≥ 20 weighted ATTACKs** (20, not 15: a
  player who stands still and mashes from spawn can otherwise arm it by accident),
  dominant side = LEFT (or RIGHT/ABOVE/BELOW — the trap side follows the dominant side).
- **Behavior:** ECHO places **2 glowing trap mines** (amber diamonds, 60 px trigger
  radius) at fixed offsets from **ECHO's current position**: 120 px and 200 px along
  the unit vector pointing from ECHO toward the player's dominant side
  (e.g. dominant side LEFT → mines at ECHO_pos + (−120, 0) and (−200, 0); if a mine
  would land within 40 px of a pillar or outside the arena, it shifts along the
  perpendicular until clear, or is skipped if no clear spot exists within 80 px).
  A mine triggers when the player is inside its radius **and** attacks: 12 damage
  + 0.8 s slow. Mines persist 12 s or until triggered. While the trigger still
  holds, ECHO re-arms them 5 s after they expire/trigger; **when the trigger no
  longer holds (disarm), all live mines fade out within 1 s and are not re-armed.**
- **Announcement:** HUD banner + ECHO'S NOTES entry: `"SIDE SNARE ARMED — you attack
  from the LEFT 73% of the time."` Mines are **always visible** (fair: the player
  can see and avoid them).
- **Counter-play:** attack from any other side for one round → `side_bias` drops,
  mines stop re-arming.
- **Test:** attack from the left 20+ times → mines appear on the left within 5 s.

### A2 — FALSE TELEGRAPH ("ECHO BAITS YOUR DODGE")

- **Trigger:** `telegraph_dodge_rate ≥ 0.60` over **≥ 8 telegraphs** (real + fake
  both count as telegraphs for the denominator; see §7.3 for the exact filter).
- **Behavior:** ECHO begins emitting **fake telegraphs** (amber, 0.45 s, §8.0) mixed
  with real ones at a **fixed ratio of 1 fake : 2 real** (no progression — the ratio
  never changes). If the player dodges during a fake telegraph, ECHO **instantly
  dashes to the player's dodge landing point** and slashes (the "punish"). Fake
  telegraphs are visually distinguishable on inspection (amber vs red, shorter) —
  the tell is fair, the habit is the trap. Note: dodging a fake **still counts**
  toward `telegraph_dodge_rate` — the metric measures reflex, not judgment; the
  counter-play is enforced by the punish damage, not by the metric.
- **Announcement:** `"FALSE TELEGRAPHS — you dodge on every flash. Not every flash
  is real."`
- **Counter-play:** don't dodge the amber flashes; wait for red.
- **Test:** dodge within 200 ms on 8+ telegraphs → amber flashes start appearing
  (at the 4–6 s cadence of §8.0, this takes ~30–50 s of deliberate play).

### A3 — OVEREXTENSION LURE ("ECHO LURES THE AGGRESSIVE")

- **Trigger:** `aggression_index ≥ 6.0` on the **rolling 10 s mean** (§7.3 — no
  reset: the window slides continuously; dipping below 6.0 for a moment does not
  restart any timer, the mean simply has to be ≥ 6.0 at the 0.5 s evaluation tick).
- **Behavior:** ECHO **retreats to the arena edge** — specifically the edge point
  **farthest from the player** that has a clear straight line from ECHO's current
  position (no pillar in between); if none is clear, the nearest arena corner —
  and holds position (no attacks for up to 3 s). The moment the player crosses the
  **vertical midline (x = 640)** chasing ECHO, ECHO performs a **counter slash
  (18 damage)** and a trap mine spawns **behind** the player (120 px opposite the
  player's movement direction). ECHO then re-engages normally. Cooldown 8 s between lures.
- **Announcement:** `"LURE — you chase everything. ECHO is waiting at the edge."`
- **Counter-play:** stop chasing; let ECHO come to you; attack only inside your
  own half for 10 s.
- **Test:** attack 6+ times per 10 s while constantly closing distance → ECHO
  retreats to the edge instead of fighting.

### A4 — RHYTHM PARRY ("ECHO COUNTS YOUR BEAT")

- **Trigger:** `rhythm_cv ≤ 0.15` over the **last 12 same-round ATTACKs** (§7.3 —
  tightened from 0.25: a CV of 0.25 still triggers for a human "varying" by ±0.2 s,
  which would make the counter-play useless).
- **Behavior:** ECHO predicts the next attack time as `last_attack_time + mean` where
  `mean` = mean of the last 12 inter-attack intervals, and raises a **parry**
  (blue flash) in a window **centered on the predicted time, ± 0.125 s** (total
  0.25 s). An attack landing inside the parry window deals **0 damage** and
  **staggers the player for 0.8 s** (cannot move or attack). Parry can trigger at
  most once per 3 s.
- **Announcement:** `"RHYTHM PARRY — your attacks have a beat. ECHO is counting it."`
- **Counter-play:** vary attack timing (pause, double-tap, delay) for 12+ attacks.
- **Test:** attack at a steady ~1.0 s rhythm 12 times (CV ≈ 0.05) → the 13th attack,
  if it lands within ±0.125 s of the predicted beat, is parried with a blue flash
  + stagger. (A verifier attacking at 0.9 s or 1.1 s rhythm triggers identically —
  the beat is measured, not assumed.)

### Adaptation rules (global)

- **Max armed at once:** 1 in Round 2, 2 in Round 3, 3 in Round 4 (priority order
  A1 → A2 → A3 → A4 by trigger time; if more triggers hold, the earliest-triggered
  stay armed).
- **Disarm (hysteresis):** an adaptation disarms when its metric stays continuously
  below (threshold − 0.10) for **10 s** (§7.2) — e.g. SIDE SNARE disarms after 10 s
  of `side_bias < 0.60`.
- **No hidden adaptations.** Every armed adaptation is listed in ECHO'S NOTES with
  its live metric value. If it is not on screen, it is not active.

## 9. Final Boss — MIRROR ("A COPY OF THE PLAYER")

Round 5 replaces ECHO with **MIRROR**, built mechanically from the run's final
`HabitProfile` (the weighted metrics of §7.3). MIRROR is not a new AI — it is the
player's recorded behavior, replayed against them.

### 9.1 How MIRROR is built

| MIRROR property | Built from player's recorded data |
|---|---|
| **Defense weights** | MIRROR blocks damage by side using the player's own attack distribution: damage taken from the player's **dominant side is reduced 80%**; damage from the player's **rarest side is increased 50%**. Applied in `GameManager.apply_damage()` (see MODULES.md): `final = round(base × modifier)`, minimum 1. E.g. an 8-damage slash from the dominant side deals `round(8 × 0.2) = 2`; from the rarest side `round(8 × 1.5) = 12`. (If you always attack from the left, MIRROR is armored on the left and exposed on the right.) |
| **Attack repertoire (de-risked: top 1 sequence, not 3)** | MIRROR replays the player's **single most-used 3-action sequence**, mined from the run's event log by a **sliding window over ATTACK and DODGE events only** (MOVE_SAMPLEs are not actions and are excluded): every consecutive triple of combat actions is one candidate sequence; the most frequent wins; ties go to the most recent. Minimum frequency **2 occurrences** — if no triple repeats, MIRROR falls back to the generic combo DASH-IN → SLASH → SLASH. The combo is executed as MIRROR's heavy attack, each step preceded by a red telegraph (§8.0) so the player can read it. |
| **Dodge timing** | MIRROR dodges the player's telegraphed attacks after a delay equal to the player's **median dodge reaction time** — median over all DODGE events with `reaction_ms ≥ 0`. If the player has **fewer than 5 such samples**, the fallback is a fixed **150 ms**. |
| **Aggression** | MIRROR's approach speed is a flat **260 px/s** (§4). Its attack frequency is the base ECHO cadence — MIRROR does **not** scale speed or frequency with `aggression_index` (cut for scope; the boss's identity comes from defense weights + the replayed combo, not from stat scaling). |
| **Appearance** | A white/ghost outline of the player's own shape (same silhouette, inverted colors) + the label "MIRROR". |

### 9.2 How MIRROR is beaten

- **Do the opposite of your habits.** Attack from your rarest side (bonus damage),
  break your rhythm (MIRROR's parry timing is tuned to your old beat), don't dodge
  on telegraphs (MIRROR feints with your own dodge timing in mind).
- MIRROR has **150 HP, 90 s timer**. Same win rule: HP to 0, or more HP at timeout.
- **If the player has no strong habits** (all metrics below thresholds — e.g. they
  varied everything), MIRROR spawns as a balanced mirror: no defense bonus/penalty,
  generic combos, median reaction 150 ms. A varied player faces a fair boss — the
  design rewards variety instead of punishing it.
- Defeating MIRROR → VICTORY screen: final score, **habits broken**, high score.
  "Habits broken" = each metric that was **above its trigger threshold at the start
  of Round 5** and is **below that threshold at the end of Round 5** (e.g.
  `side_bias` 0.73 → 0.55 = "LEFT-ATTACK HABIT BROKEN").

## 10. Scoring, High Score & Verifiability

### Scoring

| Event | Points |
|---|---|
| Damage dealt to ECHO/MIRROR | 10 per damage point |
| Round won | +500 |
| Round won with full HP (no damage taken) | +250 bonus |
| Win streak (consecutive rounds) | **Flat ×1.5 multiplier on the round-win +500 only** (not on the full-HP bonus, not on damage points), applied from the 2nd consecutive win. It never stacks: ×1.5 whether the streak is 2 or 5. |
| Defeat MIRROR | +1,000 |

- Score is shown live in the HUD and on every end screen.
- **High score:** saved locally (`user://highscore.save`, single integer + date).
  Shown on the title screen and the game-over/victory screens. No online
  leaderboard (out of scope — see SCOPE-LOCK.md).

### Verifiability (the "prove the AI learns" requirement)

- **ECHO'S NOTES panel (always visible, right side of HUD):** lists every detected
  habit with its live metric value and threshold, e.g.
  `LEFT ATTACKS 73% (≥70% → SIDE SNARE)` and whether its adaptation is ARMED.
- **Intermission panel:** full "WHAT ECHO LEARNED" summary each round.
- **PROOF MODE (toggle with F3 / a HUD button):** an overlay showing the raw live
  numbers — `side_bias`, `telegraph_dodge_rate`, `aggression_index`, `rhythm_cv`,
  event count, buffer fill, and the 3×3 zone grid. A verifier can watch a metric
  cross its threshold and see the adaptation arm within seconds. PROOF MODE is a
  debug overlay, not a gameplay feature; it never affects balance.
- **Deterministic demo script (for the video + judges):** the repo ships
  `docs/demo-script.md` — a 60-second scripted sequence ("attack from the left
  20 times → SIDE SNARE appears") that any judge can reproduce in under a minute.

## 11. HUD, Menus & Flow

### HUD (in-round, all elements always visible)

- Top-left: player HP bar (cyan) + dash cooldown pip.
- Top-right: ECHO/MIRROR HP bar (magenta / white).
- Top-center: round timer (bar + seconds), round indicator ("ROUND 3/5").
- Top-center below timer: score.
- Right side: **ECHO'S NOTES** panel (habits + armed adaptations).
- Center-screen banners (2 s): adaptation announcements, round start/end.
- Bottom-right (touch only): SLASH / DASH buttons. Bottom-left (touch only):
  virtual joystick. Keyboard/mouse hide touch controls automatically.

### Menus

- **Title:** game logo (vector text + shapes), PLAY, HOW TO PLAY, HIGH SCORE display.
  One screen, no scrolling. Background: idle arena with ECHO drifting.
- **How to Play:** one screen: controls table, the 4 adaptations with their tells,
  "the AI learns — vary your play" (3 short lines, no walls of text).
- **Intermission:** "WHAT ECHO LEARNED" (see §6).
- **Game Over:** score, high score (NEW BEST badge if beaten), rounds survived,
  top habit detected, RETRY + TITLE buttons.
- **Victory:** final score, high score, habits broken in Round 5, PLAY AGAIN + TITLE.
- **Pause:** resume, restart run, quit to title, PROOF MODE toggle, mute toggle.

### Win / Lose / Restart flow

- Lose a round → GAME OVER immediately (no continues, no lives — booth rule).
- Win Round 5 → VICTORY. Any other round win → intermission → next round.
- Restart is always one action (R / RETRY button / tap). Restart resets the recorder
  (a new run starts with a blank profile — ECHO forgets everything).
- **R key scope:** R restarts only on the game-over, victory, intermission, and
  pause screens. During a live round R does nothing (prevents accidental resets
  mid-fight). Restarting mid-round is only possible via the pause menu.

## 12. Art Direction, Audio, Tech

### Art (all original, all in-engine)

- **Style:** neon-vector / flat shapes on dark. Player: cyan circle + direction wedge.
  ECHO: magenta mirrored shape. MIRROR: white ghost outline of the player shape.
  Traps: amber diamonds. Telegraphs: red cones/lines (real), amber (fake), blue
  flash (parry). Pillars: dark slabs with neon edges.
- **No external assets:** no images, no spritesheets, no fonts, no copyrighted
  material of any kind. Everything is drawn with Godot nodes (Polygon2D, Line2D,
  Label with the default font). This removes all licensing risk.
- **Juice (cheap, in scope):** hit-stop (60 ms), screen shake on trap/counter
  (small, 0.15 s), damage numbers, slash arc swipe effect, particles on hit
  (8–12 dots, one-shot). **Out of scope:** skeletal animation, shaders, cutscenes.

### Audio (optional, minimal)

- **Synthesized SFX only** (Godot `AudioStreamGenerator` or short generated tones):
  slash, hit, dodge whoosh, trap trigger, parry clang, round-start sting, victory
  jingle. Mute toggle in pause menu. **No music, no voice, no licensed audio.**
- If SFX threatens the schedule, it is the first thing cut (game is fully playable
  silent — see SCOPE-LOCK.md).

### Tech (locked)

- **Godot 4.7.2, GDScript, 2D.** Single project, single main scene, autoloads only
  for `GameManager` and `PatternRecorder` (see MODULES.md).
- **Verified on this VM (1 Dec 2026):** official Linux x86_64 editor binary
  `4.7.2.stable.official` downloaded from github.com/godotengine/godot, SHA-512
  matches the published sums; `--headless --import` and `--headless` run of a
  smoke project both exit 0; **headless HTML5 export (`--export-release "Web"`,
  threads OFF) verified — produces valid `index.html` + `index.js` + `index.wasm`
  (39.5 MB, `\0asm` magic) + `index.pck` using the `web_nothreads_release`
  template.** Editor + export templates live in `~/workspace/echo-rival/tools/`
  (see `tools/README.md`); templates installed to
  `~/.local/share/godot/export_templates/4.7.2.stable/`.
- **JetBrains tooling (hackathon requirement — "genuinely use at least ONE JetBrains
  tool"):** development in **IntelliJ IDEA Community Edition** (free) with the
  GDScript plugin for code editing, plus **JetBrains AI / Junie** for code review
  passes. The workflow is documented in the repo README and is the basis of the
  $1,000 "Best AI-Powered Workflow Story" bonus entry (video + `docs/workflow-story.md`).
  No JetBrains tool is faked: the IDE is where the code is actually written.
- **Repo:** public GitHub repo, open-source license (MIT — see MODULES.md),
  README with play link, demo video ≤ 3 min linked from the repo and Devpost.
