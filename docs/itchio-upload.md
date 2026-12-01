# ECHO//RIVAL — itch.io Upload Note

**For the coordinator** — uploading needs a browser + an itch.io account,
which the packaging swarm cannot do headlessly. The export is ready; this
is the whole upload procedure.

## What is ready

- Export folder: `~/workspace/echo-rival-web/` (built with
  `--export-release "Web"`, threads OFF — single-threaded, no COOP/COEP
  headers needed).
- Contents: `index.html`, `index.js`, `index.wasm` (39.5 MB, `\0asm`
  magic), `index.pck`, plus Godot's helper files (`index.audio.*.js`,
  `index.png`, icons). **Upload the whole folder as a ZIP** — do not
  upload files individually.

## Upload steps (itch.io)

1. Zip the export folder: `cd ~/workspace && zip -r echo-rival-web.zip echo-rival-web`.
2. itch.io → **Upload new project** (or Dashboard → New project).
3. Title: `ECHO//RIVAL`. Kind: **HTML**. 
4. Upload `echo-rival-web.zip` as the project file. Check **"This file
   will be played in the browser"**.
5. Viewport: **1280 × 720**. Check **"Enable scrollbars"** off; mobile
   friendly: the game has touch controls (joystick + SLASH/DASH).
6. Description: paste the README's pitch + controls + the 60-second
   demo script (`docs/demo-script.md`).
7. Visibility: **Public**. Price: free. Then copy the play link into
   `README.md` (replace the placeholder) and into the Devpost submission.

## After upload — verify

- Open the itch.io page in a fresh browser, press PLAY, play Round 1.
- Press **F3** (PROOF MODE) — raw numbers must update live.
- Play a full run once and confirm the **high score persists across a
  page reload** (headless verification of `user://` save/load passed;
  the in-browser IndexedDB reload check is still open — see README).
- If the game does not start, check the browser console first; the
  single-threaded build needs no special headers, so a failure is almost
  certainly a bad ZIP layout (index.html must be at the ZIP root).
