# FAQ

## Do I need Claude Code?

Bit needs an agent program that speaks the JSON lines of `claude -p` (`--agent PROGRAM`). With none (`--agent -`), the editors and the game still work, and Bit says that it cannot think. The MCP tools work with each agent program that speaks MCP.

## Is the agent a sandbox?

No. The agent program runs as you. gamekit lets it read, search, and edit files and use the MCP tools of gamekit, with no shell command. It starts in the project folder. These limits come from Claude Code and do not make a sandbox.

## Does my voice leave the computer?

Not by default. The speech model of ztcl runs on the computer. The voice of Bit comes first from the voice engine of gamekit, then from the voice of the system. Only the words of the request go to the agent. The voice services of the internet are off until a grown-up turns them on ([voice.md](voice.md)).

## What does gamekit send over the network?

gamekit sends no data over the network of its own, except one download: the speech model, once, at the first launch, or with `gamekit --fetch-speech MODEL`. The download runs in a child process. The bridge between the MCP server and the window listens only on the loopback address, with a token. The agent program sends your messages and the files that it reads to its own service.

## Does the game run in the window?

Yes. Play in the Game tab runs the game in the C64 machine (VICE x64sc) or the NES machine (Nestopia UE), with its picture, its sound, and the keys of the pad or the joystick. Run of the C64 still uses the 6502 simulator of ztcl, which has no screen.

## Who owns what I make?

You do. The games, sprites, levels, and sounds that you make with gamekit are yours, under the license that you pick.

A new project starts with a copy of the files of a demo game (Comet Garden or Lantern Keep). These starter files are a separate work under CC BY-NC 4.0 ([licenses/game-assets.txt](../licenses/game-assets.txt)): you can change and share them, but not sell them. When you replace them with your own files, the CC BY-NC terms no longer apply to your game. The code of gamekit is GPL-3.0-or-later. It has no effect on what you make with it.

## Why Tcl dicts and not JSON?

The rows of a sprite or a level are one line each, with no quotes and no commas, so the files are short and a diff shows the pixels that changed. The models of gamekit are Tcl, and a dict reads with no parser.

## Why do the colors of the NES differ from my emulator?

The PPU of the NES makes its colors as a video signal, and each television and each emulator decodes it with its own tint. gamekit decodes the signal from the measured voltage levels of the PPU ([src/sprite/palette.zig](../src/sprite/palette.zig)).

## Where do the C64 colors come from?

They are the measurements of the VIC-II by Philip Timmermann ([references](references/README.md)).
