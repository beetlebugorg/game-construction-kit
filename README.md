# Game Construction Kit

Make Commodore 64 and NES games by talking to a little robot.

![The level editor of gamekit, with Bit at the bottom saying "OK, making it longer!"](docs/images/levels-light.png)

gamekit is a desktop app for making retro games with your voice. The whole window is your game: the sprites, the levels, the sounds, the music, and the game itself, running. Bit, a small pixel robot, is at the bottom. Click a thing, hold the space bar, and say what you want: "make this longer", "add three coins here", "make the enemy faster". An AI agent (Claude Code) works in the background and changes the game, and Bit tells you what it did. The app is made for everyone from a five-year-old to a retro expert. It needs no terminal and no settings to start. It has a big Oops button, and it gives exact numbers when you ask for them.

## Three game types

| Side scroller | Rooms | First person |
|---|---|---|
| ![A side scroller with an enemy and its settings](docs/images/things-light.png) | ![A top-down game of four rooms with a key](docs/images/rooms-light.png) | ![A maze with its map and its 3D view](docs/images/maze-light.png) |
| Run and jump. It has layers from the back to the front, enemies, coins, doors, and moving platforms. | A grid of rooms seen from above, with exits between them. | A maze that you walk in, in 3D, with walls of your own tiles. |

Each type has a demo to start from: Comet Garden (C64), Lantern Keep (NES), and Star Maze (C64).

## Bit

![Bit waiting, listening, thinking, talking, and sorry](docs/images/bit-light.png)

Bit shows what it's doing: it listens while you talk, thinks while the agent works, and talks back with a voice and a moving mouth. You can change Bit's look and voice by asking Bit ([docs/avatars.md](docs/avatars.md)).

## Talk to Bit

![Click the platform, say "make this longer", and the platform grows](docs/images/longer.gif)

Point first, then talk. "This" is what you clicked, so you never need to know that it's "object 3 on the ground layer".

- "Make this longer."
- "Put three coins here."
- "Make all the enemies faster."
- "Make a maze."
- "Make the walls red bricks."
- "Draw a sad ghost."
- "Make a spooky song."
- "Oops!" puts the last change back.

The agent gets the file, the cell, the layer, the tile, or the object with its settings through MCP ([docs/mcp.md](docs/mcp.md)).

## The editors

| | |
|---|---|
| ![The sprite editor with a moth](docs/images/sprites-light.png) | ![The sound editor with the plots of a zap](docs/images/sound-light.png) |
| **Sprites**: C64 multicolor and hires sprites, NES tiles and metasprites, and character sets, with the real limits of each machine. | **Sound**: SID and NES APU sounds, with the waveform, the envelope, the pitch, and the filter plotted. |
| ![The music editor with a happy song](docs/images/music-light.png) | ![The Game tab running the NES demo](docs/images/game-light.png) |
| **Music**: tunes for 3 SID voices or 4 APU channels, and songs for a mood. | **Game**: the game runs in the window, with VICE for the C64 and Nestopia UE for the NES. |

Every asset is a plain text file, so it diffs well in git and the agent reads and writes it directly ([docs/formats.md](docs/formats.md)).

## Install and build

You need [Zig](https://ziglang.org) 0.17.0. The build fetches the rest, and compiles VICE and Nestopia UE from their source releases.

```sh
./dev run ~/games/my-game
```

`./dev run` builds gamekit in ReleaseSafe into `zig-out/release/` and runs it. A Debug build of a plain `zig build` is several times slower in the editors and the game. To build by hand: `zig build -Doptimize=ReleaseSafe`, then `zig-out/bin/gamekit ~/games/my-game`.

An empty folder gets a demo game (`--demo c64`, `nes`, or `maze`). gamekit writes a `CLAUDE.md` and a `.mcp.json` into the folder, so Claude Code knows the file formats and finds the tools. Bit needs [Claude Code](https://claude.com/claude-code) on the PATH to think. The editors and the game work without it.

| Platform | State |
|---|---|
| macOS | Works: the window, the voice, the game, and its sound. gamekit is made and tested here. |
| Linux | The release command has a Linux target, but nobody has tested the window there yet. The game has no sound there yet, and the voice of the system needs `espeak-ng`. |
| Windows | The release command has a Windows target. Not tested yet, and the game has no sound there yet. |

gamekit ships no C64 ROM. To play a C64 game in the window, install VICE (`brew install vice` on macOS): gamekit reads the KERNAL, BASIC, and character ROMs from it at run time. A grown-up can also pick another folder of ROMs in the grown-ups' menu (hold its button for 3 seconds).

This is early software. The [plan](docs/dev/plan.md) has what works and what comes next.

## Docs

Start with the [guide](docs/guide.md). The [docs index](docs/README.md) lists each page: the editors, the voice, the file formats, the MCP tools, and the FAQ.

gamekit is built on [ztk](https://github.com/beetlebugorg/ztk) and [ztcl](https://github.com/beetlebugorg/ztcl).

## License

The code is GPL-3.0-or-later ([LICENSE](LICENSE)). The licenses of the code that the build includes are in [licenses/](licenses/).

The assets in `assets/`, the demo games and Bit, are a separate work under CC BY-NC 4.0, and the GPL does not cover them ([licenses/game-assets.txt](licenses/game-assets.txt)). What you make with gamekit is yours ([docs/faq.md](docs/faq.md#who-owns-what-i-make)).

To contribute, read [AGENTS.md](AGENTS.md) and [ISSUES.md](ISSUES.md).
