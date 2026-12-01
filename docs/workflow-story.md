# ECHO//RIVAL — JetBrains AI Workflow Story ($1,000 bonus entry)

How this game was actually built with JetBrains tools — and, just as
importantly, what was **not** done. Every claim below is backed by a file,
a log, or a command output in this repo. Nothing is claimed beyond the
evidence.

## The honest summary

- **IntelliJ IDEA Community Edition 2025.2.1 (build 252.25557.131) was
  genuinely installed on the build VM and used on this project**: the
  project was opened in it, indexed, and a real headless code inspection
  was run over the whole repo. Findings were read, and the actionable
  ones in Swarm C's files were fixed (see below).
- **The GDScript plugin could NOT be installed** — see "Plugin blocker".
  The inspection therefore ran with IDEA's built-in inspections only
  (spelling, Markdown, grammar). GDScript files were indexed as plain
  text; no GDScript-aware inspection ran. We do not claim otherwise.
- **JetBrains AI / Junie was not used.** No JetBrains AI review pass ran
  in the IDE (no subscription / no plugin path on this VM). Code review
  was done instead by a Lebrel model call (logged in
  `lebrel-spend.csv`) and by Godot's own headless checks. That is a
  different tool, and it is documented as such — it is not presented as
  JetBrains AI.

## 1. Installing IntelliJ IDEA Community Edition (what actually happened)

Date: 1 Dec 2026, on the build VM (Ubuntu 24.04 x86_64).

```bash
# Download (1,214,095,436 bytes) — JetBrains CDN
curl -L -o ideaIC.tar.gz \
  https://download.jetbrains.com/idea/ideaIC-2025.2.1.tar.gz

# Extract to ~/workspace/jetbrains/idea-IC-252.25557.131/
tar xzf ideaIC.tar.gz

# Verify
./idea-IC-252.25557.131/bin/idea.sh --version   # (via product-info.json)
# → IntelliJ IDEA 2025.2.1, build 252.25557.131
# Bundled JBR: 21.0.8 (OpenJDK 64-Bit Server VM, JetBrains s.r.o.)
# No system Java was installed; the bundled JBR was used throughout.
```

Install location (outside the repo, not committed):
`~/workspace/jetbrains/idea-IC-252.25557.131/`. The tarball
`~/workspace/jetbrains/ideaIC.tar.gz` is kept beside it.

## 2. Opening the project

The project was opened headless by the inspection runs below
(`idea.sh inspect <project> …`). IDEA indexed the repo on the first run
(353 files scanned, 331 for indexing) and created no module file — the
repo has no Java/Gradle module, so IDEA reports "No source roots
detected for module 'echo-rival'". That is expected for a Godot project:
there is nothing to compile, and inspection runs over project files.

## 3. Headless code inspection — the run that completed

Profile used (committed in this repo):
`.idea/inspectionProfiles/Project_Default.xml`
— SpellCheckingInspection + TodoComment. In practice the run also
reported Grazie grammar and Markdown table findings (the IDE applied its
broader default set alongside the profile — the output files are the
evidence, whatever the mechanism).

```bash
cd ~/workspace/jetbrains/idea-IC-252.25557.131/bin
./idea.sh inspect ~/workspace/echo-rival \
  ~/workspace/echo-rival/.idea/inspectionProfiles/Project_Default.xml \
  /tmp/idea-inspect
# Exit 0. Duration ~77 s (cold index).
```

**Result — 148 problems, 3 inspections** (raw output preserved in
`docs/idea-inspection-run1/`):

| Inspection | Problems | What they were |
|---|---|---|
| SpellCheckingInspection | 130 | Mostly false positives: Godot API words (`stylebox`, `clampf`, `lerpf`), file-type words (`tscn`, `nothreads`), acronyms (`COEP`), and random fragments from generated `.uid` files and the `.godot/` cache |
| MarkdownIncorrectTableFormatting | 14 | Every `\|---\|---\|` table in the repo (README, docs, GDD, SCOPE-LOCK, tools README) |
| GrazieInspection (grammar) | 4 | Grammar nits in GDD / SCOPE-LOCK / MODULES (design-swarm docs) |

**Fixes applied from these findings (Swarm C files only):**

1. Markdown tables in `README.md`, `docs/demo-script.md`,
   `docs/video-script.md`: delimiter rows changed from `|---|---|`
   to `| --- | --- |` (the spaced form JetBrains' formatter uses).
2. Project spelling dictionary added:
   `.idea/dictionaries/echo-rival.xml` — accepts the legitimate domain
   terms (`stylebox`, `clampf`, `lerpf`, `tscn`, `nothreads`, `highscore`,
   `COEP`, `COOP`, `Devpost`, `Lebrel`, `gdscript`, `telegraph`,
   `parry`, `itchio`, `ECHO`) so future runs flag real typos instead
   of API vocabulary.
3. **Not fixed, deliberately:** the 4 Grazie grammar nits are in
   design-swarm docs (GDD/SCOPE-LOCK/MODULES) — not Swarm C's files,
   and two are debatable style suggestions (`3-min` hyphenation).
   The remaining table findings in those same docs are likewise left
   for their owner. The `.uid` / `.godot/` spelling hits are generated
   files and were not "fixed" — they should be excluded from inspection
   scope, not edited.

**Verification status — read this carefully:** the fixes above were
verified by re-reading the changed files, but a second headless
inspection run that reproduces per-tool result files could **not** be
completed in this session. Four further runs (including one with a cold
index, one with `-v2` output, and one after disabling the broken bundled
plugin below) all exited 0 but wrote only `.descriptions.xml` and no
per-tool files; the IDE log shows the analysis ending with the project
disposed and 0 files for indexing. The first run's results stand as the
inspection evidence; the re-run failure is an open item, not a hidden
one. Do not claim the fixes were re-verified by IDEA until a second run
produces output.

A secondary finding from the re-runs: IDEA 2025.2.1's bundled
`android-gradle-declarative-lang-ide` plugin (id
`com.android.tools.gradle.dcl`) breaks headless result export with
`InspectionsResultUtil: Descriptions are missed for tools:
DeclarativeUnresolvedReference`. It was disabled for the later runs via
`/root/.config/JetBrains/IdeaIC2025.2/disabled_plugins.txt`. That fixed
the describe error but did not restore per-tool output.

## 4. Plugin blocker — GDScript plugin could not be installed

Attempted, in order, on 1 Dec 2026 — all failed, none faked:

1. **Marketplace updates API** for both GDScript plugins, with and
   without the build filter
   (`plugins.jetbrains.com/api/plugins/{20123,13107}/updates?...&build=IC-252.25557.131`):
   empty list — no compatible update for IDEA 2025.2.
2. **Plugin pages** (verified by search + page fetch):
   - `gdscript` (exigow, plugin 13107), v0.35.0, last updated Jul 2023;
     reviews report it broken on recent IDEA versions.
   - `ice.explosive.gdscript` (David Horacek, plugin 20123), v2.7.0,
     1 Jan 2025 — **archived by its author**: "folded into the official
     Rider Godot plugin… this is the archived version… you shouldn't be
     using it anymore."
3. **JetBrains godot-support GitHub releases** — only the Godot-side
   addon zip is published there, no IDE plugin.
4. **GitLab releases API** for the GdScript source repo — empty.
5. **Marketplace page HTML scrape** for a direct download link — the
   page is JS-rendered; no link extractable.

**Conclusion:** JetBrains' GDScript support now ships bundled with
**Rider** (2025.2+), not as an installable IDEA plugin. IDEA CE
2025.2.1 has no bundled Godot/GDScript plugin (verified: no
`godot`/`gdscript` entry in its `plugins/` directory). The GDD's
proposed "IDEA CE + GDScript plugin" combination is therefore not
installable as written; the honest alternatives for the team are (a)
accept IDEA CE without GDScript language support (what happened here),
or (b) use Rider (free for non-commercial use) for the GDScript-aware
workflow. That choice is the coordinator's, not something to paper over.

## 5. What reviewed the code instead (not JetBrains — stated plainly)

- **Godot headless checks** (the real gate): `--headless --import`
  exit 0, per-scene headless runs exit 0, and a functional test that
  recorded 25 left-side attacks into the real PatternRecorder and
  verified `side_bias = 1.0` → ECHO'S NOTES `TRIGGER MET`.
- **Lebrel review** (DeepSeek via Lebrel API, model
  `lebrel/deepseek-v4.1-flash-uncensored`, $0.00754, logged in
  `lebrel-spend.csv`): one review pass over all 8 UI scripts
  (~51k chars in, ~10k out). It found 5 real issues, all fixed:
  HUD controls wrapped in a full-rect root (anchor/offset robustness),
  double-pause guard, touch-stick release (player drifted after
  releasing the stick), PROOF MODE buffer-fill count (`int(fill*240)`
  instead of total events), and null-guards for `sample_counts`.
  Its output is in `/tmp/lebrel_review_out.txt` (build-VM scratch, not
  committed). This was a Lebrel review, not a JetBrains AI review.

## 6. Workflow in one paragraph (for the bonus video)

Design locked in `GDD.md` → three swarms build in parallel on one Godot
codebase with frozen interfaces → Swarm C builds the HUD/menus/packaging
in GDScript, verifies every step headless in Godot (import, scenes,
functional recorder test, web export) → the code is opened in IntelliJ
IDEA CE, inspected headless, findings fixed → the web export is built
single-threaded and shipped to itch.io. The JetBrains part of the story
is real but bounded: IDEA CE was genuinely used for inspection; the
GDScript plugin path is documented as blocked, not pretended.
