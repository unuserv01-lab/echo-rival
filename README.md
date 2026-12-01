# ECHO//RIVAL

> *"Your greatest opponent is your own intelligence."*

A 2D arena duel against **ECHO**, an AI opponent that **records your action
patterns and adapts to exploit them**. Win with the same strategy too often
and ECHO learns to punish it. The final boss is **MIRROR** — a copy of your
own behavior, built from everything ECHO recorded. To win, do the one thing
the AI cannot predict: **change**.

Built with **Godot 4.7.2** (GDScript) for the **Cloud9 x JetBrains "Sky's The
Limit"** hackathon — **Category 3: Event Mini Game**. Submission language is
English. Deadline: 12 Jan 2027 11:00 PST (13 Jan 2027 02:00 WIB).

## Play

**Play link:** *(itch.io link — added by the coordinator after upload;
see `docs/itchio-upload.md`)*

Or run it locally: open the project in Godot 4.7.2 and press Play, or serve
the web export (`python3 -m http.server` in the export folder).

## Controls

| Action | Keyboard | Mouse | Touch |
| --- | --- | --- | --- |
| Move | WASD / Arrow keys | Hold left button = move toward cursor | Left virtual joystick |
| Slash | J or Z | Left click (toward cursor) | SLASH button |
| Dash (i-frames) | K, X, or Space | Right click (toward cursor) | DASH button |
| Pause | P or Esc | Pause button (HUD) | Pause button (HUD) |
| Restart / confirm | R / Enter | Click button | Tap button |
| Proof mode | F3 | PROOF button (HUD) | — |

## How the AI learns (the whole game, in 30 seconds)

Every attack, dodge and movement sample you make is recorded locally
(in-memory only, nothing leaves your machine). Four adaptations arm when
your habits cross exact, visible thresholds — and every one is announced
on screen:

| Adaptation | Trigger | Tell | Counter-play |
| --- | --- | --- | --- |
| **SIDE SNARE** | Attack from one side ≥ 70% (20+ attacks) | Amber diamond mines on your favourite side | Attack from the other side |
| **FALSE TELEGRAPH** | Dodge on ≥ 60% of telegraphs (8+ telegraphs) | Amber flashes — fake, shorter than red | Don't dodge amber; wait for red |
| **LURE** | Aggression ≥ 6.0 (rolling 10 s) | ECHO retreats to the far edge and waits | Stop chasing; let ECHO come to you |
| **RHYTHM PARRY** | Attack rhythm CV ≤ 0.15 (last 12 attacks) | Blue flash on your beat | Vary your timing |

**ECHO'S NOTES** (right side of the HUD) shows every habit with its live
value and threshold. **PROOF MODE** (F3) shows the raw numbers and the 3×3
recording grid. The intermission screen after each round lists everything
ECHO learned and how to beat it. Round 5 replaces ECHO with **MIRROR**:
armored on your dominant side (+80% damage reduction), exposed on your
rarest side (+50% damage), replaying your own most-used combo.

**Judge proof (60 seconds):** see `docs/demo-script.md` — attack from the
left 20 times and SIDE SNARE appears.

## Scoring

Damage dealt: 10 pts per damage point · Round won: +500 (×1.5 on a win
streak, from the 2nd consecutive win) · Flawless round: +250 · Defeat
MIRROR: +1,000. High score is saved locally (`user://highscore.save`).

## Project layout

```
echo-rival/
├── project.godot / export_presets.cfg / icon.svg   # web export, threads OFF
├── GDD.md / SCOPE-LOCK.md / MODULES.md             # locked design + contracts
├── scenes/  main, arena, player, echo (A) · hud + menus/* (C)
├── scripts/
│   ├── core/    gameplay, rounds, input, telegraphs (Swarm A)
│   ├── ai/      recorder, metrics, adaptations, MIRROR (Swarm B)
│   ├── shared/  frozen event schema + game state
│   └── ui/      HUD, notes, proof mode, menus, touch, SFX, high score (Swarm C)
├── docs/    demo-script.md · video-script.md · workflow-story.md · itchio-upload.md
└── .github/workflows/export-web.yml   # headless import + web export on push
```

## Build / export (verified on this VM)

Godot binary (only this one): `tools/Godot_v4.7.2-stable_linux.x86_64`
— 4.7.2.stable.official. Export templates are installed at
`~/.local/share/godot/export_templates/4.7.2.stable/`.

```bash
GODOT=tools/Godot_v4.7.2-stable_linux.x86_64
$GODOT --headless --path . --import          # must exit 0
$GODOT --headless --path . --export-release "Web" ../echo-rival-web/index.html
# → index.html + index.js + index.wasm (nothreads) + index.pck
```

The Web preset is **single-threaded** (`variant/thread_support=false`), so
the export needs no COOP/COEP headers and loads on plain static hosts and
itch.io.

## JetBrains workflow

The project is genuinely developed in **IntelliJ IDEA Community Edition**
(free) with the GDScript plugin, and reviewed with JetBrains AI / Junie
where available. The exact setup, inspection runs and findings fixed are
documented in `docs/workflow-story.md` — the basis of the $1,000 "Best
AI-Powered Workflow Story" bonus entry. Nothing about JetBrains usage is
claimed beyond what that document evidences.

## Status / honesty notes

- **High-score persistence on web:** save/load round-trips verified
  headless on native `user://` (Godot maps it to IndexedDB on web). A
  reload-persistence check **in a real browser has not been run yet** — if
  it ever fails there, the high score is session-only and this line will
  say so. Nothing is faked.
- **Autoloads:** `PatternRecorder` (Swarm B) and `GameManager` (Swarm A)
  are both registered in `project.godot`. Entry scene is the title
  screen (`scenes/menus/title.tscn`); PLAY loads `scenes/main.tscn`,
  whose `main.gd` auto-starts the run.
- **Open integration item (needs coordinator/A):** `main.tscn` does not
  yet instance `hud.tscn`, and `GameManager` sets phases without changing
  scenes — so in a live run the HUD and the intermission / game-over /
  victory menus never appear on their own. The menus are built for the
  scene-swap path (`GameManager` adds `change_scene_to_file` calls on
  phase transitions; `start_next_round()` already supports returning to
  Main). Until that lands, the HUD/menus are verified standalone (see
  above) but not yet visible in a full run.
- **Art & audio:** 100% in-engine. All art is Polygon2D/Line2D vector
  shapes on `#0A0E1A`; all SFX are synthesized at runtime
  (`AudioStreamGenerator`/`AudioStreamWAV`). Zero external assets.

## License

MIT — see `LICENSE`.
