# Game

The Game tab builds the game of the target and runs it.

## C64

- **Build** compiles the game script (`game.tcl`, in the 6502 subset of Tcl of ztcl) to `build/NAME.prg`. Load it on a C64 with `LOAD "NAME",8` and `RUN`.
- **Run** runs the script in the 6502 simulator of ztcl, and shows the text of the screen, the count of the writes to the SID, and the cycles. The simulator has no picture of the screen yet.
- **Export assets** writes `build/sprites-c64.tcl`: one `ztcl::board::data` line for each frame of each C64 sprite, 64 bytes apart from $C000, with the sprite pointer of each frame for bank 3 of the VIC-II.

The C64 build needs a ztcl with `ztcl::c64`. When the ztcl of gamekit has none, gamekit runs the `ztcl` program of the environment variable `GAMEKIT_ZTCL`, else `ztcl` from the PATH, when that program has `ztcl c64`.

## NES

The NES has no game backend yet. **Export assets** writes `build/NAME.nes`, an NROM file with the tiles of each NES tile set and the frames of each NES sprite in its CHR ROM, and `build/chr-map.txt` with the tile number of each frame. Its program only stops the CPU, so an emulator shows the tiles in its viewer of the pattern tables.

The plan of the NES backend and of the emulators in this tab is in [docs/dev/plan.md](dev/plan.md).
