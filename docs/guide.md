# Guide

The window of gamekit is the game: the editors Sprites, Levels, Sound, Music, and Game. Bit, at the bottom left, is the way to talk to the agent ([voice.md](voice.md)): hold the space bar and talk. The status bar at the bottom shows the selection.

## Start

```sh
./dev run ~/games/my-game
```

`./dev run` builds gamekit in ReleaseSafe and runs it. A Debug build of a plain `zig build` is several times slower.

In an empty folder, gamekit makes a demo project, one for each game type: "Comet Garden", a side scroller for the C64 (`--demo c64`, the default); "Lantern Keep", a game of rooms for the NES (`--demo nes`); or "Star Maze", a first person maze for the C64 (`--demo maze`). `--demo none` makes no demo. gamekit also writes two files for the agent program:

- `CLAUDE.md`: the file formats, the tools, and how to read "this" in a request.
- `.mcp.json`: the MCP server of gamekit, `gamekit --mcp .`. Approve the server when Claude Code asks.

## The first run

The first time gamekit opens a new project, Bit says hi and asks which of the 3 game types to make: a side scroller, where you run and jump; a game of rooms, seen from above; or a maze that you walk in, in 3D. Press a big button or say it. Bit makes a starter game, then shows one thing at a time, and each step ends when you do it:

1. Click a thing on the map.
2. Hold the space bar and tell Bit what to change.
3. Press Oops! to put a change back.
4. Press Play.

Next goes on to the next step, and Skip ends the tour. The tour comes only once.

![Bit asks what game to make](images/firstrun-light.png)

| Flag | Meaning |
|---|---|
| `--agent PROGRAM` | The agent program behind Bit. The default is `claude` from the PATH; `-` is none. |
| `--fetch-speech MODEL` | Downloads a speech model. The window runs it at the first launch. |
| `--dark` | The dark color scheme. |
| `--headless` | No window on the screen, for tests and screenshots. |
| `--demo c64\|nes\|maze\|none` | The demo project of an empty folder. |
| `--eval SCRIPT` | Tcl to run after the window is built. |
| `--mcp [folder]` | The MCP server, for the agent program. |
| `--script FILE` | Runs a Tcl file in a headless app, for the tests and `./dev`. |

gamekit uses the theme `pixel` of ztk: the pixel font Press Start 2P, lines of 2 pixels, and stepped corners.

## Work with the agent

1. Hold the space bar and ask Bit for an asset: "Make a knight with two walking pictures."
2. The agent writes the file. The editor reloads it, and you see it.
3. Click the part that you want to change, and say what to change: "make this platform longer", "this is too bright", "the end of this sound is too long". Oops! puts it back.
4. The agent calls the MCP tool `selection`, and gets the file, the layer, the tile, the object, or the pixels that you clicked. It edits the file, checks it, and looks at a screenshot of the editor.

You can also edit in the editors yourself: paint pixels, paint tiles, and change the parameters of a sound. The editors write the file at the end of each change, and the agent reads the file again.

## The editors

- [Sprites](sprites.md): C64 sprites, NES tiles, and tile sets.
- [Levels](levels.md): side scrollers, and top-down rooms.
- [Sound](sound.md): SID and APU sounds, described in words, with each parameter plotted.
- [Music](music.md): tunes on a grid of notes, and songs for a mood.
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
| `music/*.tune` | Tunes of the Music editor. |
| `game.tcl` | The game script of the target, or the `main` of `project.gk`. |
| `build/` | The output of the Game editor. |
| `.gamekit/` | The state of the window: the port of the bridge, the selection, and the WAV file of Play. |

Each asset file is a Tcl dict in plain text, so you and the agent can read it, change it, and keep it in git.
