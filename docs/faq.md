# FAQ

## Do I need Claude Code?

Bit needs an agent program that speaks the JSON lines of `claude -p` (`--agent PROGRAM`). With none (`--agent -`), the editors and the game still work, and Bit says that it cannot think. The MCP tools work with each agent program that speaks MCP.

## Is the agent a sandbox?

No. The agent program runs as you. gamekit lets it read and edit files and use the MCP tools of gamekit, with no shell command, and it starts in the project folder; that is a limit of Claude Code, not a sandbox.

## Does my voice leave the computer?

Not by default. The speech model of ztcl runs on the computer, and the voice of Bit is the voice of the system. Only the words of the request go to the agent. The voice services of the internet are off until a grown-up turns them on ([voice.md](voice.md)).

## What does gamekit send over the network?

Nothing. The bridge between the MCP server and the window listens only on the loopback address, with a token. The agent program sends your messages and the files that it reads to its own service.

## Does the game run in the window?

Not yet. For the C64, Run uses the 6502 simulator of ztcl, which has no screen. Milestone 2 plans VICE for the C64 and Nestopia UE for the NES in the Game tab ([docs/dev/plan.md](dev/plan.md)).

## Why Tcl dicts and not JSON?

The rows of a sprite or a level are one line each, with no quotes and no commas, so the files are short and a diff shows the pixels that changed. The models of gamekit are Tcl, and a dict reads with no parser.

## Why do the colors of the NES differ from my emulator?

The PPU of the NES makes its colors as a video signal, and each television and each emulator decodes it with its own tint. gamekit decodes the signal from the measured voltage levels of the PPU ([src/sprite/palette.zig](../src/sprite/palette.zig)).

## Where do the C64 colors come from?

They are the measurements of the VIC-II by Philip Timmermann ([references](references/README.md)).
