# Game Construction Kit

Make Commodore 64 and NES games by talking to an AI agent, and see every piece of the game while you do.

gamekit is a desktop app that you talk to. The whole window is your game: editors for the parts of a retro game (sprites, tiles, levels, sounds) and the game itself, running. A small robot named Bit sits in the corner. Hold the space bar, tell Bit what you want, and the AI agent behind it (Claude Code) changes the game while Bit tells you what it did. It's made to be easy enough for a young child: no terminal, no settings to start, and a big Oops button.

The trick is pointing. You don't need to know that the thing you're looking at is "object 3 in the ground layer". Click it, say "make this longer", and the agent gets the file, the cell, the layer, the tile, or the object with its properties through MCP.

## What's in it

- **Sprites**: C64 multicolor and hires sprites, NES tiles and metasprites, with the real palette limits of each machine, animation frames, and the bytes the hardware wants.
- **Levels** of 3 game types: side scrollers with layers and objects, top-down maps made of rooms with exits, and first person mazes that you walk in, in a 3D view beside the map. Your sprites show up as the objects, and enemies, coins, doors, and platforms have settings that Bit changes by voice.
- **Sound**: describe a sound in words, and the agent fills in the chip parameters. The tab plots the waveform, the envelope, the pitch sweep, and the filter of the SID (or the duty and sweep of the NES APU), and plays it.
- **Game**: builds the C64 game with `ztcl c64` and runs it in a 6502 simulator, and exports NES tiles to a `.nes` file.
- **MCP tools** for the agent: the selection, screenshots of each editor, checks of each file, and more ([docs/mcp.md](docs/mcp.md)).

Every asset is a plain text file, so it diffs nicely in git and the agent can read and write it directly.

## Try it

You need Zig 0.17.0.

```sh
zig build -Doptimize=ReleaseFast
zig-out/bin/gamekit ~/games/comet-garden
```

An empty folder gets a small demo game: a C64 side scroller, or an NES dungeon with `--demo nes`. The app also writes a `CLAUDE.md` and a `.mcp.json` into the folder, so Claude Code knows the file formats and finds the tools.

Start with the [guide](docs/guide.md). Then read about the [sprites](docs/sprites.md), [levels](docs/levels.md), [sound](docs/sound.md), [music](docs/music.md), and [game](docs/game.md) tabs, the [file formats](docs/formats.md), and the [FAQ](docs/faq.md).

## Status

This is early. Milestone 1 (the editors, the selection, and MCP) works. Next is the game running live in the window, with VICE for the C64 and Nestopia UE for the NES. The [plan](docs/dev/plan.md) has the details.

gamekit is built on [ztk](https://github.com/beetlebugorg/ztk) and [ztcl](https://github.com/beetlebugorg/ztcl).

## License

GPL-3.0-or-later ([LICENSE](LICENSE)). The licenses of the code that the build includes are in [licenses/](licenses/).

The assets in `assets/` (the demo games and the art of Bit) are a separate work under CC BY-NC 4.0, not the GPL ([licenses/game-assets.txt](licenses/game-assets.txt)). What you make with gamekit is yours ([docs/faq.md](docs/faq.md#who-owns-what-i-make)).

To contribute, read [AGENTS.md](AGENTS.md) and [ISSUES.md](ISSUES.md).
