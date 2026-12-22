# Bit's look and voice

You change Bit by talking to Bit: "Bit, give yourself a hat", "Bit, make yourself green", "Bit, talk like a robot", "Bit, go back to normal". Bit asks its agent to make the change through the MCP tools below. Then it shows the change and talks in its new look and voice. You need no editor and no file. A grown-up can open the same files in the editors to fine-tune them.

## What Bit keeps

Bit always keeps these. A tool rejects a change that breaks one of them, and Bit says why in plain words ("I need my mouth to talk, so I kept it"):

- The six states: idle, listening, thinking, speaking, sorry, and download. Each state has at least one frame.
- A mouth layer: at least the shapes `rest` and `open`, with an anchor point inside the face.
- A size from 16 x 16 to 32 x 32 cells, and at most 16 colors.

Each change is one undo step: "undo" and the Oops! button restore the last look or voice. "Bit, go back to normal" restores the Bit that ships with gamekit.

## The avatar pack

An avatar is a folder (a pack). Bit's own pack ships in `assets/bit/` under CC BY-NC 4.0. A changed Bit is saved in the project as `.gamekit/avatar/`. A project with no such folder uses the Bit that ships with gamekit.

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
| `colors` | Optional: the letter of each color in the text grids (`{"a": "#1d2238"}`). It keeps the letters steady, and keeps a new color that no cell uses yet. A color of a PNG with no entry gets the next free letter. |
| `states` | For each state: `frames` (the PNG names) and `fps`. |
| `mouth.anchor` | `[x, y]`: the top left cell of the mouth on each frame. |
| `mouth.shapes` | The PNG of each shape: `rest` and `open` at least, and also `A`, `E`, `O`, `U`, `MBP`, `FV`, and `L` (L and TH). A missing shape uses the nearest one: `open` for A, E, O, U, and L, and `rest` for MBP and FV. |
| `mouth.on` | The states that draw the mouth (sorry has its own mouth in its frames). |
| `blink` | Optional: the PNGs of a blink and its anchor. |
| `schemes` | The colors that change on the light or the dark scheme (`{"light": {"#from": "#to"}}`), so each scheme keeps its contrast. |
| `lights` | Optional: the color of the light of each state, for `./dev check contrast`. |

`tools/avatar/bit-pack.tcl` writes the pack of Bit from its art.

The check on save: only PNG and JSON files, each PNG at the size of the pack, 16 colors at most, the names in `avatar.json`, and no other file, and a folder of 1 MB at most. The pack holds no script.

## Lip sync

The mouth moves with the voice, for each avatar and each voice:

- When the voice backend gives the timing of its phonemes or visemes, Bit draws the mouth shape of each one at its time.
- When it gives none, Bit reads the loudness of the sound that plays, about 60 times a second. A quiet sound shows `rest`, a loud one `open`, and a sound in between shows the shape in between (`E`, then `A`). So each voice moves each mouth.

## The voice

A voice is a base voice and its settings, in `.gamekit/voice.json` of the project:

| Field | Meaning |
|---|---|
| `base` | The name of a voice of the system, as `voices` lists it, or empty for the default voice of the backend. |
| `pitch` | -12 to +12 semitones. |
| `speed` | 0.5 to 2.0. |
| `character` | Effects for a character: `robot` (a ring modulator), `echo`, `tiny` (higher and faster), `giant` (lower and slower). Each has a strength from 0 to 1. |

A voice pack is a voice of a local engine that gamekit supports: its model files and a `voice.json` with the name, the language, the engine, and the license. gamekit makes no voice from a recording of a person.

In the grown-ups' menu, "Bit's look..." shows each frame, mouth shape, and color of the look, with the place of the mouth, and a grown-up paints the cells (the right button clears one). With the keyboard, the arrow keys move over the cells, Return or space paints one, and Delete clears it. "Bit's voice..." shows the base voice, the pitch, the speed, the character, and its strength as sliders and buttons, with a test line. Bit on the bar is the live preview. Each change keeps the rules above and is one undo step.

## The MCP tools

| Tool | What it does |
|---|---|
| `avatar` `get` | The look of Bit: the colors, and the frames and mouth shapes as text grids of color letters, as the sprite format has. |
| `avatar` `set` | Changes the look with the fields `colors`, `paint` (rows over each frame of each state, for a hat), `state` + `frame` + `rows`, `shape` + `rows`, `anchor`, and `name`. Rejects a change that breaks the rules above, and gives the reason. One undo step. |
| `avatar` `reset` | Back to the Bit that ships with gamekit. |
| `voice` `get` | The voice of Bit and the voices of this computer. |
| `voice` `set` / `reset` | Changes the base voice, the pitch, the speed, the character, or the strength. `reset` goes back to normal. One undo step. |
| `preview` | Bit says a line in its look and voice now, and gives a PNG of Bit. |

The agent gets them with the other tools of gamekit. The system prompt directs the agent to use them when the child talks to Bit about Bit, and to answer in the new voice.
