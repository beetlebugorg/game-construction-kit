# Guide

gamekit is a window with two parts. At the left, a terminal pane runs the agent program, Claude Code by default. At the right, the tabs of the editors show the game: Sprites, Levels, Sound, and Game. The status bar at the bottom shows the selection: the part of an asset that you clicked last.

## Start

```sh
zig build -Doptimize=ReleaseFast
zig-out/bin/gamekit ~/games/my-game
```

In an empty folder, gamekit makes a demo project: "Comet Garden" for the C64 (`--demo c64`, the default) or "Lantern Keep" for the NES (`--demo nes`). `--demo none` makes no demo. gamekit also writes two files for the agent program:

- `CLAUDE.md`: the file formats, the tools, and how to read "this" in a request.
- `.mcp.json`: the MCP server of gamekit, `gamekit --mcp .`. Approve the server when Claude Code asks.

| Flag | Meaning |
|---|---|
| `--agent PROGRAM` | The program of the terminal pane. The default is `claude` from the PATH, else your shell. |
| `--dark` | The dark color scheme. |
| `--headless` | No window on the screen, for tests and screenshots. |
| `--demo c64\|nes\|none` | The demo project of an empty folder. |
| `--eval SCRIPT` | Tcl to run after the window is built. |
| `--mcp [folder]` | The MCP server, for the agent program. |
| `--script FILE` | Runs a Tcl file in a headless app, for the tests and `./dev`. |

gamekit uses the theme `pixel` of ztk: the pixel font Press Start 2P, lines of 2 pixels, and stepped corners. The terminal pane keeps a monospace font.

## Work with the agent

1. Ask for an asset in the terminal: "Make a 16x16 NES knight with two walking frames."
2. The agent writes the file. The editor reloads it, and you see it.
3. Click the part that you want to change, and say what to change: "make this platform two tiles longer", "this pixel is too bright", "the end of this sound is too long".
4. The agent calls the MCP tool `selection`, and gets the file, the layer, the tile, the object, or the pixels that you clicked. It edits the file, checks it, and looks at a screenshot of the editor.

You can also edit in the editors yourself: paint pixels, paint tiles, and change the parameters of a sound. The editors write the file at the end of each change, and the agent reads the file again.

## The tabs

- [Sprites](sprites.md): C64 sprites, NES tiles, and tile sets.
- [Levels](levels.md): side scrollers, and top-down rooms.
- [Sound](sound.md): SID and APU sounds, described in words, with each parameter plotted.
- [Game](game.md): the build and the run of the game.

The [formats](formats.md) page has the keys of each file, and the [MCP tools](mcp.md) page has each tool.

## The files of a project

| File | What it is |
|---|---|
| `project.gk` | The name, the target (`c64` or `nes`), and the game script. |
| `sprites/*.sprite` | Sprites. |
| `tilesets/*.tiles` | Tile sets for the levels. |
| `levels/*.level` | Levels. |
| `sounds/*.sound` | Sounds. |
| `game.tcl` | The game script of the C64, in the 6502 subset of Tcl of ztcl. |
| `build/` | The output of the Game tab. |
| `.gamekit/` | The state of the window: the port of the bridge, the selection, and the WAV file of Play. |

Each asset file is a Tcl dict in plain text, so you and the agent can read it, change it, and keep it in git.
