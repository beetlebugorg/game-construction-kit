# FAQ

## Do I need Claude Code?

No. The terminal pane runs any program (`--agent PROGRAM`), or your shell. The editors work with no agent program. The MCP tools work with each agent program that speaks MCP.

## Is the terminal pane a sandbox?

No. The agent program runs as you, with your files and your network. gamekit gives it no more and no less. Read its permission prompts before you approve a command.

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
