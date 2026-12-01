# ECHO//RIVAL — Demo Script (judge-reproducible)

**Goal:** prove that ECHO records your habits and adapts to exploit
them — with no explanation needed beyond what is on screen.

**Timing (measured in the shipped build, 1 Dec 2026):** the full proof
takes **about 2 minutes from a cold start** — Round 1 builds the habit,
Round 2 arms the adaptation. No adaptation can arm in Round 1 (max
armed = 0); the trigger condition is met there, the arming happens in
Round 2. Do not expect mines inside the first 60 seconds.

**Setup:** open the play link, press PLAY. Round 1.

## The script (SIDE SNARE, GDD §8 A1)

1. **0:00–0:05 — orient.** You spawn left (cyan), ECHO spawns right
   (magenta). Move toward ECHO with WASD / arrows.
2. **0:05–0:55 — attack from the LEFT, 20+ times (Round 1).** Stand to
   the LEFT of ECHO and slash (J / Z / left click) every time you are in
   range. Do not attack from any other side. Watch the right-side panel:
   - `ECHO'S NOTES` → `SIDE BIAS LEFT: …%` climbs with every slash.
   - At 20 attacks the line reads `TRIGGER MET` (threshold ≥ 70%).
   - **Nothing arms yet — Round 1 never adapts.** That is by design.
3. **~1:00 — win Round 1.** 13 landed slashes kill ECHO (8 damage each),
   or finish the 60 s timer ahead on HP. The intermission screen shows
   "WHAT ECHO LEARNED" — your left-attack habit is listed there.
4. **Round 2 — top up, then watch ECHO adapt.** Events from Round 1
   decay to half weight in Round 2, so attack from the LEFT ~10 more
   times to push the weighted count back above 20. Then:
   - The center banner appears:
     > **"ECHO NOTICED YOU ALWAYS ATTACK FROM THE LEFT"**
   - Two amber diamond mines appear on ECHO's left. Step into one while
     attacking: 12 damage + slow. The NOTES line now reads `ARMED`.
   - **If the mines do not appear:** mashing non-stop pins your
     aggression high, and A3 LURE can take Round 2's single adaptation
     slot first. Stop attacking for ~10–20 s (LURE disarms after 10 s
     below its threshold), keep attacking from the left, and SIDE SNARE
     arms. In Round 3 (2 slots) it arms regardless.
5. **Counter-play (optional, +20 s):** attack from the RIGHT for the rest
   of the round. `SIDE BIAS` falls; after 10 continuous seconds below
   60% the mines fade and SIDE SNARE disarms.

## What the judge just saw

- A metric computed live from your own actions (`side_bias` ≥ 0.70 over
  ≥ 20 weighted attacks).
- A named, announced behavior change (trap mines placed on your dominant
  side), not a hidden difficulty bump.
- A fair tell (mines are always visible) and a working counter-play
  (switch sides → disarm).

## The other three adaptations (same structure)

Like SIDE SNARE, no adaptation arms in Round 1 (cap 0) — build the habit
in Round 1, it arms from Round 2 onward.

| Adaptation | Do this deliberately | You will see |
| --- | --- | --- |
| FALSE TELEGRAPH | Dodge within 200 ms on 8+ telegraphs (red flashes) | Amber fake flashes appear (1 fake : 2 real); dodging a fake is punished |
| LURE | Attack 6+ times per 10 s while constantly closing distance | ECHO retreats to the far edge; cross the midline and eat an 18-damage counter |
| RHYTHM PARRY | Attack at a steady ~1.0 s rhythm, 12 times | Blue flash on your beat; the 13th on-beat attack is parried + you stagger 0.8 s |

## Proof mode (for skeptics)

Press **F3** at any time. PROOF MODE shows the raw numbers — `side_bias`,
`telegraph_dodge_rate`, `aggression_index`, `rhythm_cv`, event count,
buffer fill (n/240) and the 3×3 zone grid. Watch a number cross its
threshold and the adaptation arm within seconds.
