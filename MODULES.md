# ECHO//RIVAL — Module Boundaries (for the 3 build swarms)

**Version:** 1.0 — LOCKED (Design swarm, 1 Dec 2026)
**Design source of truth:** `GDD.md` v1.0. **Scope source of truth:** `SCOPE-LOCK.md`.
**Engine:** Godot 4.7.2, GDScript, 2D. Toolchain in `~/workspace/echo-rival/tools/`
(editor binary `Godot_v4.7.2-stable_linux.x86_64` — use it, do not download another
version). Repo layout below is the **Godot project root** (`echo-rival/` repo).

## Rules of parallel work

1. **One swarm owns each top-level directory tree.** You edit only your files.
   Anything shared lives in `scripts/shared/` and changes only via the coordinator.
2. **Interfaces are contracts, not suggestions.** The function signatures in §4 are
   frozen. If a signature must change, all three swarms agree first (via coordinator).
3. **No swarm blocks another's first day:** Swarm A builds the arena + player +
   ECHO movement with a **stub AI** (`EchoAI.decide()` returning "approach + slash");
   Swarm B builds the recorder + adaptations against the **event API** using a
   scripted fake player; Swarm C builds menus/HUD with **mock data**. Integration
   happens when B's `HabitProfile` plugs into A's ECHO and C's HUD.
4. **Commit discipline:** small commits, one feature per commit, never commit a red
   project. Headless check before every push:
   `Godot_v4.7.2-stable_linux.x86_64 --headless --path . --import` must exit 0.

## Repository layout

```
echo-rival/                     # Godot project root + public GitHub repo
├── project.godot               # (C) owns; A/B request changes via coordinator
├── export_presets.cfg          # (C) owns — Web preset, threads OFF
├── icon.svg                    # (C) original vector mark
├── LICENSE                     # (C) MIT
├── README.md                   # (C) play link, controls, JetBrains workflow
├── docs/
│   ├── demo-script.md          # (C) 60-second judge-reproducible proof script
│   ├── video-script.md         # (C) ≤3 min video shot list + narration
│   └── workflow-story.md       # (C) JetBrains AI workflow ($1,000 bonus entry)
├── scenes/
│   ├── main.tscn               # (A) root scene: arena + player + echo + HUD
│   ├── arena.tscn              # (A)
│   ├── player.tscn             # (A)
│   ├── echo.tscn               # (A) ECHO + MIRROR share this scene
│   ├── hud.tscn                # (C) HUD incl. ECHO'S NOTES panel + PROOF MODE
│   └── menus/
│       ├── title.tscn          # (C)
│       ├── how_to_play.tscn    # (C)
│       ├── intermission.tscn   # (C)
│       ├── game_over.tscn      # (C)
│       ├── victory.tscn        # (C)
│       └── pause.tscn          # (C)
├── scripts/
│   ├── shared/
│   │   ├── events.gd           # (B) event Dictionary schema + constants — FROZEN
│   │   └── game_state.gd       # (A) enums: RoundPhase, Side, DamageSource
│   ├── core/                   # (A) SWARM A — core gameplay
│   │   ├── game_manager.gd     # autoload: rounds, score, HP, win/lose, restart
│   │   ├── round_manager.gd    # timer, intermission flow, round setup
│   │   ├── player.gd           # movement, slash, dash, HP, damage intake
│   │   ├── echo_base.gd        # ECHO movement, base slash/dash, telegraph emit
│   │   ├── arena.gd            # bounds, pillars, 3x3 zone lookup
│   │   ├── input_manager.gd    # keyboard + mouse + touch → action events
│   │   ├── projectile.gd       # (unused unless a trap needs it — probably delete)
│   │   ├── trap_mine.gd        # mine node: arm, trigger radius, explode
│   │   └── telegraph.gd        # telegraph node: real/fake, wind-up, commit
│   ├── ai/                     # (B) SWARM B — adaptive AI
│   │   ├── pattern_recorder.gd # autoload: event ring buffer, decay, metrics
│   │   ├── habit_profile.gd    # metric snapshot struct + Round-5 freeze
│   │   ├── echo_ai.gd          # decision layer: base behavior + adaptations
│   │   ├── adaptations.gd      # A1–A4 trigger checks, arm/disarm, timers
│   │   ├── mirror_boss.gd      # MIRROR build from HabitProfile + combo replay
│   │   └── difficulty.gd       # per-round speed + max-armed table
│   └── ui/                     # (C) SWARM C — visuals + packaging
│       ├── hud.gd              # HP/timer/score/notes binding, banners
│       ├── echo_notes.gd       # ECHO'S NOTES panel (live metrics)
│       ├── proof_mode.gd       # F3 overlay (raw numbers + zone grid)
│       ├── menus.gd            # title/how-to/game-over/victory/pause logic
│       ├── touch_controls.gd   # virtual joystick + SLASH/DASH buttons
│       ├── sfx.gd              # synthesized SFX (first cut if slipping)
│       └── high_score.gd       # user://highscore.save load/save
├── tools/                      # (design swarm, already present — DO NOT MOVE)
│   ├── Godot_v4.7.2-stable_linux.x86_64   # editor binary (verified)
│   ├── Godot_v4.7.2-stable_export_templates.tpz
│   └── SHA512-SUMS.txt
└── .github/workflows/
    └── export-web.yml          # (C) CI: headless import + web export on push
```

## Swarm ownership

### (a) Swarm A — Core gameplay: arena, controls, rounds, score

Owns: `scenes/main.tscn`, `scenes/arena.tscn`, `scenes/player.tscn`,
`scenes/echo.tscn`, `scripts/core/*`, `scripts/shared/game_state.gd`.

Delivers:
- 1280×720 arena, bounds, 4 pillars (movement + slash blocking), 3×3 zone lookup.
- Player: move (260 px/s), slash (8 dmg, 90 px/90°, 0.35 s cd), dash (140 px,
  1.2 s cd, 0.18 s i-frames), HP 100, damage intake, hit-stop 60 ms.
- ECHO base body: same kit, speed per `difficulty.gd` table, movement + base
  slash/dash. **Starts with a stub AI** (approach + slash) so the game is playable
  on day 1 before Swarm B plugs in.
- `InputManager`: keyboard (WASD/arrows, J/Z slash, K/X/Space dash, P pause, R
  restart-on-end-screens, F3 proof mode) + mouse (click slash toward cursor,
  right-click dash) + touch (joystick + buttons, via Swarm C's `touch_controls.gd`
  feeding the same action events). Exposes `get_move_vector() -> Vector2`,
  `is_action_just_pressed(action: String) -> bool` with actions
  `"move"`, `"slash"`, `"dash"`, `"pause"`, `"restart"`, `"proof_mode"`.
- `GameManager` (autoload): round flow, HP, score (§10 of GDD), win/lose/restart,
  `apply_damage(target, base_amount, side) -> int` (applies MIRROR defense weights).
- `RoundManager`: 60 s / 90 s timer, round setup, intermission trigger.
- `Telegraph` + `TrapMine` nodes (visual + timing per GDD §8.0/§8-A1; the *decision*
  of when to spawn them belongs to Swarm B).

### (b) Swarm B — Adaptive AI: recorder, behavior, difficulty, boss-copy

Owns: `scripts/ai/*`, `scripts/shared/events.gd`.

Delivers:
- `PatternRecorder` (autoload): the 5 event types, 240-event ring buffer, per-round
  decay `weight = 0.5^(current_round - event_round)`, metric computation every
  0.5 s (§7.3). Exposes the interface in §4.
- `HabitProfile`: snapshot struct (all 6 metrics + dominant/rarest side + top-1
  3-action sequence + median dodge reaction). Frozen at Round 5 start for MIRROR.
- `EchoAI.decide()`: base behavior (approach, slash, retreat when low HP) +
  adaptation hooks. Receives `HabitProfile` every tick; returns an action dict.
- `Adaptations`: A1–A4 trigger evaluation (thresholds + minimum samples), arm/disarm
  with 10 s hysteresis, per-round max-armed cap, announcement signals.
- `MirrorBoss`: builds MIRROR from the frozen `HabitProfile` (defense weights,
  top-1 combo replay with telegraphs, median dodge delay with 150 ms fallback).
- `Difficulty`: per-round table (speed 240/240/250/260; max armed 0/1/2/3).

### (c) Swarm C — Visuals + packaging: art, HUD, menus, web demo, repo, video

Owns: `scenes/hud.tscn`, `scenes/menus/*`, `scripts/ui/*`, `project.godot`,
`export_presets.cfg`, `icon.svg`, `LICENSE`, `README.md`, `docs/*`,
`.github/workflows/*`.

Delivers:
- All art in-engine (Polygon2D/Line2D, palette §12 of GDD). No external assets.
- HUD: HP bars, timer, score, round indicator, ECHO'S NOTES panel (live metrics
  from `PatternRecorder`), center banners, PROOF MODE overlay (F3).
- Menus: title, how-to-play, intermission ("WHAT ECHO LEARNED"), game over,
  victory (incl. "habits broken"), pause (resume/restart/quit/proof/mute).
- Touch controls: virtual joystick + SLASH/DASH buttons, auto-hidden on
  keyboard/mouse, feeding `InputManager` action events.
- Synthesized SFX via `AudioStreamGenerator` (slash/hit/dodge/trap/parry/stings),
  mute toggle. First cut if slipping.
- High score: `user://highscore.save` (int + date); verify persistence across
  reloads on the web build.
- Web export: `export_presets.cfg` Web preset, **threads OFF** (single-threaded,
  no COOP/COEP needed), hosted on **itch.io**. CI workflow: headless import +
  web export on every push.
- Repo: public GitHub, MIT license, README (play link, controls, JetBrains
  workflow note). `docs/demo-script.md` (60 s proof), `docs/video-script.md`
  (≤3 min video), `docs/workflow-story.md` (JetBrains AI workflow, $1,000 bonus).

## Frozen interfaces (§4) — the contracts between swarms

### `PatternRecorder` (autoload, Swarm B → used by A, B, C)

```gdscript
# events.gd — event Dictionary schema (FROZEN):
# {"type": "ATTACK"|"DODGE"|"MOVE_SAMPLE"|"DAMAGE_TAKEN"|"STAGGER"|"ROUND_END",
#  "t": float,            # round time in seconds
#  "round": int,          # 1..5
#  ...type-specific fields per GDD §7.1...}

func record_event(event: Dictionary) -> void
func get_profile() -> HabitProfile          # current weighted metrics
func get_event_count() -> int
func get_buffer_fill() -> float             # 0.0..1.0 of the 240 slots
func reset_run() -> void                    # blank profile for a new run
func freeze_for_boss() -> HabitProfile      # snapshot at Round 5 start
```

### `HabitProfile` (Swarm B → used by B, C)

```gdscript
class_name HabitProfile
var side_bias: float            # 0.25..1.0
var dominant_side: int          # Side enum (LEFT/RIGHT/ABOVE/BELOW)
var rarest_side: int
var telegraph_dodge_rate: float # 0..1
var aggression_index: float     # 0..~10
var rhythm_cv: float            # 0..~1, -1.0 = insufficient data
var retreat_share: float        # 0..1
var top_combo: Array            # top-1 3-action sequence, e.g. ["DASH","SLASH","SLASH"]
var median_dodge_ms: float      # -1.0 = fewer than 5 samples → use 150 ms fallback
var sample_counts: Dictionary   # {"attacks": n, "telegraphs": n, ...}
```

### `EchoAI` (Swarm B → called by Swarm A's `echo_base.gd`)

```gdscript
func decide(delta: float, echo_state: Dictionary, player_state: Dictionary,
            profile: HabitProfile) -> Dictionary
# Returns {"action": "APPROACH"|"RETREAT"|"SLASH"|"DASH"|"TELEGRAPH"|"FAKE_TELEGRAPH"
#          |"PARRY"|"PLACE_MINES"|"LURE"|"IDLE",
#          "target": Vector2, "telegraph_kind": "REAL"|"FAKE"}
# Signals: adaptation_armed(name: String, detail: String),
#          adaptation_disarmed(name: String)
```

### `GameManager` (autoload, Swarm A → used by B, C)

```gdscript
signal round_started(round_no: int)
signal round_ended(won: bool, reason: String)
signal run_ended(victory: bool, final_score: int)
signal adaptation_announced(text: String)   # center banner
func apply_damage(target: Node, base_amount: int, side: int) -> int
func add_score(points: int) -> void
func get_score() -> int
func get_round() -> int
func get_time_left() -> float
```

### `InputManager` (Swarm A → used by C's touch controls)

```gdscript
func get_move_vector() -> Vector2
func is_action_just_pressed(action: String) -> bool   # "slash" | "dash" | "pause" | "restart" | "proof_mode"
func is_touch_active() -> bool   # true once a touch input is seen → show touch UI
```

### `HUD` data binding (Swarm C reads, never writes game state)

- `hud.gd` reads `GameManager` (HP, timer, score, round) and `PatternRecorder`
  (via `get_profile()`) every frame; it never calls `record_event` or `decide`.
- `echo_notes.gd` renders one line per metric: `name, value, threshold, armed?`.
- `proof_mode.gd` renders raw numbers + zone grid when `proof_mode` is on.

## Integration order (coordinator's checklist)

1. **Day 1:** A: arena + player + stub ECHO + input. B: recorder + metrics with a
   scripted fake player. C: title + HUD skeleton with mock data. **Web export smoke
   test (C) — must pass day 1.**
2. **Day 2:** B plugs `EchoAI.decide()` into A's `echo_base.gd`; A1 + telegraph
   system live. C binds HUD to real `get_profile()`.
3. **Day 3:** A2, A3, A4 live; intermission panel shows real learned habits.
4. **Day 4:** MIRROR boss; victory screen; high score; PROOF MODE.
5. **Day 5:** SFX (if kept), juice, demo-script rehearsal, video recording,
   repo polish, Devpost submission draft.

## Out-of-bounds (any swarm — do not do these)

- Do not change a frozen interface without coordinator approval.
- Do not add a file outside your owned trees.
- Do not add an external asset (image/font/audio file) — everything is generated
  or drawn in-engine.
- Do not add a feature from the SCOPE-LOCK.md OUT list.
- Do not rename a scene or script another swarm references.
