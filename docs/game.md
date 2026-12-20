# Game

The Game tab builds the game of the target and runs it.

## C64

- **Build** compiles the game script (`game.tcl`, in the 6502 subset of Tcl of ztcl) to `build/NAME.prg`. Load it on a C64 with `LOAD "NAME",8` and `RUN`.
- **Run** runs the script in the 6502 simulator of ztcl, and shows the text of the screen, the count of the writes to the SID, and the cycles. The simulator has no picture of the screen yet.
- **Export assets** writes `build/sprites-c64.tcl`: one `ztcl::board::data` line for each frame of each C64 sprite, 64 bytes apart from $C000, with the sprite pointer of each frame for bank 3 of the VIC-II, and the proc `sprite_NAME_show SLOT FRAME X Y`, which shows a frame on one of the 8 sprites of the VIC-II, in the colors of the sprite, at the pixel X Y of the screen. It writes the sprite pointer in the screen at $C400, so a game shows a level first, or selects bank 3 and that screen itself. For each level drawn from a C64 character set, it also writes `build/level-NAME-c64.tcl`: the characters at $C800, the first screen (40 x 25 cells) at $C400, and the proc `level_NAME_show`, which turns on the multicolor characters and fills the color RAM. The file also has `level_NAME_things`, 7 numbers for each object (kind, x, y, moves, speed, range, and the points of a coin or 1 for a locked door), and `level_NAME_where I FRAME`, which sets `level_NAME_x` and `level_NAME_y` to the place of object I at a frame, in pixels. The sprites then have $C000 to $C3FF, 16 frames. For a first person level the file has a raycaster in character mode instead: the map, the tables of the rays, and the characters of the tile set, with `level_NAME_show`, `level_NAME_frame`, `level_NAME_step` (the joystick of port 2: left and right turn, up and down walk), and `level_NAME_play`, about 11 frames a second. It uses $C000 to $CFFF, $6000 to $67FF, and $8000 to $887F, so it has no room for the sprites of the other export. The map has at most 16 x 16 cells ([research](dev/research/c64-raycast.md)).
- **GAMEKIT_ZTCL**: with this variable set to the path of a `ztcl` program, the build and the run of the C64 game use its `ztcl::c64` in place of the one inside gamekit. The export of a first person level needs `ztcl::board::data`, which the ztcl inside gamekit does not have yet.

The build and the run use the module `ztcl::c64` of the ztcl in gamekit. `ztcl::board::poke` and the other commands of memory need a ztcl from 2026-12-20 or later; the ztcl that ztk pins now rejects them with "not a command of the 6502" until ztk moves its pin.

## NES

- **Export** writes `build/NAME.nes`: an NROM file with the tiles of each NES tile set and the frames of each NES sprite in its CHR ROM, and `build/chr-map.txt` with the tile number of each frame. Its program is a preview: the first screen of the first NES level, with its 4 color sets and the attribute table of its squares, and the first NES sprite as a metasprite of 2 x 2 tiles at the spawn object.
- **Play** exports and plays the file in the NES machine, Nestopia UE, in the tab: the picture at twice its size, the sound, and the pad on the keys. Click the picture first. The keys are the arrows, X for A, Z for B, Return for Start, and Tab for Select. **Pause** stops the clock of the machine, and **Reset** presses its reset button.

The game script of the NES does not build yet: ztcl has no NES board. [docs/dev/plan.md](dev/plan.md) has what it needs.

![The Game tab playing the NES demo, with the knight in the keep](images/game-light.png)

## The machines

The machine runs one frame when the clock says one is due, at 60.1 frames a second for the NES. The sound goes to the default output of the system on macOS; other systems play the picture with no sound for now. The MCP tool `game` lets the agent play too: it holds buttons for some frames and looks at the screen, or reads a byte of the RAM.
