# ECHO//RIVAL — Scope Lock

**Version:** 1.0 — LOCKED (Design swarm, 1 Dec 2026)
**Design source of truth:** `GDD.md` (v1.0, reviewed by Lebrel, all findings fixed).
**Rule:** if it is not in the GDD, it is not in the game. If it is in the OUT list
below, do not build it even if it looks easy. Any change to this lock needs the
coordinator's approval — the build swarms do not re-open scope on their own.

---

## Godot feasibility verdict — GODOT IS FEASIBLE (verified, not assumed)

Checked on this VM, 1 Dec 2026, Ubuntu 24.04 x86_64:

| Check | Result |
|---|---|
| `which godot` | Empty — no pre-installed binary (as expected). |
| Editor download | Godot **4.7.2-stable** Linux x86_64 (74 MB) from github.com/godotengine/godot — downloaded in ~7 s. |
| Checksum | SHA-512 matches the published `SHA512-SUMS.txt` (`9aa00f7a…`). |
| Editor runs headless | `./Godot_v4.7.2-stable_linux.x86_64 --version` → `4.7.2.stable.official.ed1daf0bf`. |
| Headless project import + run | Smoke project (`project.godot` + one scene + one script): `--headless --import` exit 0, `--headless` run exit 0, script output printed. |
| Export templates | Official `Godot_v4.7.2-stable_export_templates.tpz` (1,221 MB) downloaded; HTML5 (web) export verified — see below. |

**HTML5 export verification (the delivery target) — VERIFIED 1 Dec 2026:** the
official templates were installed to `~/.local/share/godot/export_templates/4.7.2.stable/`
(SHA-512 of the `.tpz` matches the published sums) and a headless
`--export-release "Web"` (threads OFF preset) of a smoke project ran on this VM and
produced a complete, valid set: `index.html` + `index.js` + `index.wasm` (39.5 MB,
magic bytes `\0asm`, valid WebAssembly) + `index.pck`. The JS references the
`nothreads` template — the single-threaded build, which needs no COOP/COEP headers.
**Verdict: Godot + HTML5 export works on this VM. No fallback needed.** The
packaging swarm re-runs this exact export against the real project; the smoke
project and outputs are in `/tmp/godot-smoke` and `/tmp/godot-smoke-web`.

- **Fallback (only if web export breaks during the build):** plain HTML5/JS canvas
  game in the same repo, same design, same adaptation rules. The GDD is written
  engine-agnostically enough (events, metrics, thresholds) that a JS port of the
  recorder + AI is a 1–2 day job. The fallback is a contingency, not the plan —
  do not start it unless the coordinator orders it.
- **Toolchain location:** `~/workspace/echo-rival/tools/` holds the editor binary,
  the zip, the templates `.tpz`, and `SHA512-SUMS.txt`. Build swarms use this
  binary; do not download a different Godot version.

## IN scope (must ship for the demo to count)

1. **Core loop:** title → 5 rounds (60 s / 90 s) → intermission → victory/game over
   → instant restart. High score saved locally.
2. **Controls:** keyboard + mouse + touch (virtual joystick + SLASH/DASH buttons),
   all through one `InputManager`.
3. **Pattern recorder:** the 5 event types, 240-event ring buffer, per-round decay
   (§7.1–7.2 of the GDD), 6 habit metrics (§7.3).
4. **All 4 adaptations** (A1 SIDE SNARE, A2 FALSE TELEGRAPH, A3 OVEREXTENSION LURE,
   A4 RHYTHM PARRY) with exact triggers, announcements, and counter-play.
5. **Telegraph system** (§8.0): real (red, 0.6 s) + fake (amber, 0.45 s), 4–6 s cadence.
6. **MIRROR boss (de-risked):** defense weights by side, top-1 replayed combo,
   median dodge reaction (150 ms fallback), 150 HP / 90 s.
7. **Verifiability surfaces:** ECHO'S NOTES panel, intermission "WHAT ECHO LEARNED",
   PROOF MODE overlay (F3), `docs/demo-script.md`.
8. **HUD + menus:** title, how-to-play, intermission, game over, victory, pause.
9. **Art:** neon-vector shapes drawn in-engine only. Zero external assets.
10. **Web demo:** HTML5 export, **threads OFF** (single-threaded — no COOP/COEP
    headers required), hosted on **itch.io** (primary). Playable from a link.
11. **Repo + license:** public GitHub repo, MIT license, README with play link.
12. **Video:** ≤ 3 min demo video + script (`docs/video-script.md`), following the
    demo script (§10) so judges see the AI learn.
13. **JetBrains proof:** code actually written in IntelliJ IDEA Community Edition
    (+ GDScript plugin); `docs/workflow-story.md` documents the AI-assisted
    workflow for the $1,000 bonus.

## OUT of scope (explicitly cut — do not build)

- Online leaderboard / accounts / any networked feature / multiplayer.
- Second weapon, combos, inventory, items, power-ups, XP/levels.
- More than 4 adaptations, or any hidden/unannounced adaptation.
- MIRROR sequence mining beyond top-1 (no top-3, no aggression-scaled speed).
- Music, voice acting, licensed audio. (Synthesized SFX only, and SFX is the first
  cut if the schedule slips.)
- Skeletal animation, shaders, cutscenes, story mode, dialogue.
- Additional arenas, arena randomization, day/night, weather.
- Mobile app builds (Android/iOS), desktop builds, Steam.
- Automated playtesting bots, analytics, telemetry, crash reporting.
- Any VALORANT / League of Legends / Riot names, characters, art, or assets —
  everything is original by rule, not just by preference.
- A second game mode (endless, survival, versus, tutorial level). The 5-round run
  IS the game.

## Cut order (if the schedule slips — cut in this order, top first)

1. Synthesized SFX (game is fully playable silent).
2. Screen shake / particles / hit-stop juice (keep damage numbers).
3. A4 RHYTHM PARRY (the hardest adaptation to tune; A1–A3 carry the demo).
4. PROOF MODE overlay (ECHO'S NOTES + intermission still prove learning).
5. The $1,000 workflow-story video angle (keep the main demo video).

**Never cut:** the recorder, A1, A2, MIRROR, the web demo, the repo/license, or the
3-minute video. Cutting any of those kills the submission.

## Schedule shape (for the coordinator)

- Buildable in **days, not weeks**, by 3 parallel swarms on one Godot codebase
  (see `MODULES.md` for ownership boundaries).
- Day-1 critical path: telegraph system → recorder → A1 → web export smoke test.
  If the telegraph system or the web export is not working by end of day 1, the
  coordinator is told immediately — those are the two schedule killers.
- Deadline: 12 Jan 2027 11:00 PST = 13 Jan 2027 02:00 WIB. Target internal
  completion: **5 Jan 2027**, leaving a week for video, submission, and buffer.

## Known risks (accepted, with mitigation)

| Risk | Mitigation |
|---|---|
| Web export host headers (COOP/COEP) | Export threads OFF; itch.io primary host. Verified in the packaging swarm's first export test. |
| High-score persistence on web (`user://` → IndexedDB) | Packaging swarm verifies a reload keeps the score; if it doesn't persist, the high score becomes session-only and the GDD line is corrected — game still shippable. |
| GDScript plugin for IntelliJ lags Godot 4.7 syntax | Code is plain GDScript; if the plugin breaks, editing falls back to any text editor — the JetBrains *workflow* (IDE + AI review) is what is documented, not the plugin. |
| A2 fake-telegraph tuning feels unfair | Fakes are always amber + shorter; punish only triggers on a dodge during a fake. Playtest threshold: a first-time player must be able to finish Round 2. |
| MIRROR feels impossible for a one-trick player | Defense modifier is 80% reduction, not immunity; rarest-side bonus is +50%. A player who switches sides wins. Intermission hints say so explicitly. |
| Lebrel trial credit ends 3 Dec 2026 22:00 WIB | Design review is already done and logged (`lebrel-spend.csv`, $0.00641). Build swarms do not depend on Lebrel. |
