# ECHO//RIVAL — Video Script (≤ 3 minutes)

Demo video for the Cloud9 x JetBrains submission (Devpost + repo). All
gameplay is captured from the real web build; no staged footage. Total
runtime target: **2:45**.

## Shot list + narration

| Time | Shot | Narration (voiceover) |
| --- | --- | --- |
| 0:00–0:15 | Title screen, idle arena, ECHO drifting. | "ECHO//RIVAL. A duel against an AI that learns how you play — and uses it against you." |
| 0:15–0:35 | Round 1 gameplay: move, slash, dash. HUD callouts (HP, timer, score). | "Move, slash, dash. Simple. But every attack, dodge and step is recorded — locally, nothing leaves your machine." |
| 0:35–1:05 | Round 1 habit build: attack from the left 20 times. ECHO'S NOTES side-bias climbs to TRIGGER MET; win the round; intermission "WHAT ECHO LEARNED". | "Attack from the left twenty times, and ECHO notices. Round 1 never adapts — it only records. But ECHO already knows." |
| 1:05–1:30 | Round 2: top-up attacks from the left; banner: "ECHO NOTICED YOU ALWAYS ATTACK FROM THE LEFT"; amber mines appear. | "Round 2. ECHO strikes back — SIDE SNARE, mines on your favourite side. The adaptation is announced, visible, and fair." |
| 1:30–1:45 | Press F3 — PROOF MODE overlay: raw numbers + zone grid. | "Press F3 and there is nothing hidden: the raw metrics, the thresholds, the event count. A judge can watch a number cross its line and the adaptation arm." |
| 1:45–2:10 | Quick cuts: FALSE TELEGRAPH (amber fake flash → punish), LURE (ECHO retreats to the edge → counter slash), RHYTHM PARRY (blue flash → stagger). | "Dodge every flash, and ECHO starts faking them. Chase everything, and ECHO lures you. Attack on a beat, and ECHO counts it." |
| 2:10–2:35 | Round 5: MIRROR (white ghost). Attack from dominant side: tiny damage numbers. Switch to rarest side: big damage. Victory screen, habits broken. | "Round 5 is MIRROR — you, fighting back. Armored where you always attack, exposed where you never do. The only way to win is to change." |
| 2:35–2:45 | Title screen + play link + repo link on screen. | "ECHO//RIVAL. Your greatest opponent is your own intelligence. Play it at the link below." |

## Recording notes

- Capture at 1280×720 from the itch.io / web build (single-threaded
  export, no special headers needed).
- Keep the HUD and ECHO'S NOTES visible in every gameplay shot — the
  learning must be *seen*, not narrated.
- The SIDE SNARE segment follows `docs/demo-script.md` exactly so any
  judge can reproduce it in about two minutes from a cold start
  (Round 1 builds the habit, Round 2 arms the adaptation — nothing arms
  in Round 1 by design).
- Narration is optional voiceover; on-screen text carries the same
  message if recorded silent.
- No music, no licensed audio: in-game SFX are synthesized at runtime.
