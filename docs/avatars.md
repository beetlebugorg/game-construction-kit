# Bit's look and voice

A child changes Bit by talking to Bit: "Bit, give yourself a hat", "Bit, make yourself green", "Bit, talk like a robot", "Bit, go back to normal". Bit asks its agent to make the change through the MCP tools below. Then it shows the change and talks in its new look and voice. You need no editor and no file. A grown-up can open the same files in the editors to fine-tune them.

## What Bit keeps

Bit always keeps these. A tool refuses a change that breaks one of them, and Bit says why in plain words ("I need my mouth to talk, so I kept it"):

- The six states: idle, listening, thinking, speaking, sorry, and download. Each state has at least one frame.
- A mouth layer: at least the shapes `rest` and `open`, with an anchor point inside the face.
- A size from 16 x 16 to 32 x 32 cells, and at most 16 colors.

Each change is one undo step: "undo" and the Oops! button bring the last look or voice back. "Bit, go back to normal" brings back the Bit that ships with gamekit.

## The avatar pack

An avatar is a folder (a pack). Bit's own pack ships in `assets/bit/` under CC BY-NC 4.0. A changed Bit is saved in the project as `.gamekit/avatar/`, and a grown-up can keep it as the default for new projects in the app data folder.

| File | What it holds |
|---|---|
| `avatar.json` | The name, the size of a cell grid, the colors, the states, the mouth, and the blink. |
| `STATE-N.png` | Frame N of a state, one PNG for each frame, at one pixel a cell. |
| `mouth-SHAPE.png` | A mouth shape, drawn over each frame at the anchor. |
| `blink-N.png` | Optional: the frames of a blink, drawn over the eyes. |

The fields of `avatar.json`:

| Field | Meaning |
|---|---|
| `name` | The name of the look, such as "Bit" or "Bit with a hat". |
| `size` | `[w, h]` in cells, from 16 to 32. |
| `states` | For each state: `frames` (the PNG names) and `fps`. |
| `mouth.anchor` | `[x, y]`: the top left cell of the mouth on each frame. |
| `mouth.shapes` | The PNG of each shape: `rest` and `open` at least, and also `A`, `E`, `O`, `U`, `MBP`, `FV`, and `L` (L and TH). A missing shape uses the nearest one (`open` for A, E, O, U, and L; `rest` for MBP and FV). |
| `mouth.on` | The states that draw the mouth (sorry has its own mouth in its frames). |
| `blink` | Optional: the PNGs of a blink and its anchor. |
| `schemes` | The colors that change on the light or the dark scheme (`{"light": {"#from": "#to"}}`), so each scheme keeps its contrast. |
| `lights` | Optional: the color of the light of each state, for `./dev check contrast`. |

`tools/avatar/bit-pack.tcl` writes the pack of Bit from its art.

The check on save: only PNG and JSON files, each PNG at the size of the pack, 16 colors at most, the names in `avatar.json` and nothing else, and a folder of 1 MB at most. The pack holds no script.

## Lip sync

The mouth moves with the voice, for each avatar and each voice:

- When the voice backend gives the timing of its phonemes or visemes, Bit draws the mouth shape of each one at its time.
- When it gives none, Bit reads the loudness of the sound that plays, about 60 times a second. A quiet sound shows `rest`, a loud one `open`, and a sound in between shows the shape in between (`E`, then `A`). So each voice moves each mouth.

## The voice

A voice is a base voice and its settings, in `voice.json` of the project (and of the app data folder for the default):

| Field | Meaning |
|---|---|
| `base` | The engine and its voice: `system:Samantha`, `system:espeak-ng/en`, or `ours:NAME` for the local voice engine of ztcl when it comes. |
| `pitch` | -12 to +12 semitones. |
| `speed` | 0.5 to 2.0. |
| `character` | Effects for a character: `robot` (a ring modulator), `echo`, `tiny` (higher formants), `giant` (lower formants). Each has a strength from 0 to 1. |

A voice pack is a voice of a local engine that gamekit supports: its model files and a `voice.json` with the name, the language, the engine, and the license. gamekit makes no voice from a recording of a person.

In the grown-ups' menu, "Bit's look..." shows each frame, mouth shape, and color of the look, with the place of the mouth, and a grown-up paints the cells (the right button clears one). "Bit's voice..." shows the base voice, the pitch, the speed, the character, and its strength as sliders and buttons, with a test line. Bit on the bar is the live preview. Each change keeps the rules above and is one undo step.

## The MCP tools

| Tool | What it does |
|---|---|
| `avatar` `get` | The look of Bit: the colors, and the frames and mouth shapes as text grids of color letters, as the sprite format has. |
| `avatar` `set` | Changes the look with the fields `colors`, `paint` (rows over each frame of each state, for a hat), `state` + `frame` + `rows`, `shape` + `rows`, `anchor`, and `name`. Refuses a change that breaks the rules above, with the reason. One undo step. |
| `avatar` `reset` | Back to the Bit that ships with gamekit. |
| `voice` `get` | The voice of Bit and the voices of this computer. |
| `voice` `set` / `reset` | Changes the base voice, the pitch, the speed, the character, or the strength; or goes back to normal. One undo step. |
| `preview` | Bit says a line in its look and voice now, and gives a PNG of Bit. |

The agent gets them with the other tools of gamekit. The system prompt asks it to use them when the child talks to Bit about Bit, and to answer in the new voice.
