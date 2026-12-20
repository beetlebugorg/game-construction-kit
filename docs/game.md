# Game

The Game tab builds the game of the target and runs it.

## C64

- **Build** compiles the game script (`game.tcl`, in the 6502 subset of Tcl of ztcl) to `build/NAME.prg`. Load it on a C64 with `LOAD "NAME",8` and `RUN`.
- **Run** runs the script in the 6502 simulator of ztcl, and shows the text of the screen, the count of the writes to the SID, and the cycles. The simulator has no picture of the screen yet.
- **Export assets** writes `build/sprites-c64.tcl`: one `ztcl::board::data` line for each frame of each C64 sprite, 64 bytes apart from $C000, with the sprite pointer of each frame for bank 3 of the VIC-II, and the proc `sprite_NAME_show SLOT FRAME X Y`, which shows a frame on one of the 8 sprites of the VIC-II, in the colors of the sprite, at the pixel X Y of the screen. It writes the sprite pointer in the screen at $C400, so a game shows a level first, or selects bank 3 and that screen itself. For each level drawn from a C64 character set, it also writes `build/level-NAME-c64.tcl`: the characters at $C800, the first screen (40 x 25 cells) at $C400, and the proc `level_NAME_show`, which turns on the multicolor characters and fills the color RAM. The file also has `level_NAME_things`, 7 numbers for each object (kind, x, y, moves, speed, range, and the points of a coin or 1 for a locked door), and `level_NAME_where I FRAME`, which sets `level_NAME_x` and `level_NAME_y` to the place of object I at a frame, in pixels. The sprites then have $C000 to $C3FF, 16 frames. For a first person level the file has a raycaster in character mode instead (below).
- **GAMEKIT_ZTCL**: with this variable set to the path of a `ztcl` program, the build and the run of the C64 game use its `ztcl::c64` in place of the one inside gamekit. The export of a first person level needs `ztcl::board::data`, which the ztcl inside gamekit does not have yet.

The build and the run use the module `ztcl::c64` of the ztcl in gamekit. `ztcl::board::poke` and the other commands of memory need a ztcl from 2026-12-20 or later; the ztcl that ztk pins now rejects them with "not a command of the 6502" until ztk moves its pin.

### The first person view on the C64

The file of a first person level has the map, the tables of the rays, the characters of the tile set, and the objects, with these procs:

- `level_NAME_show` shows the view, and `level_NAME_frame` draws it again.
- `level_NAME_step` reads the joystick of port 2: left and right turn, up and down walk. A walk into a door opens it. A locked door (red) opens only after the key; an open door is green.
- `level_NAME_things` moves the enemies and picks up a key or a coin under the player: `level_NAME_key` becomes 1, and `level_NAME_score` grows by the points of the coin. An enemy that meets the player sends the player back to the start.
- `level_NAME_sprites` places the sprites of the objects in the view.
- `level_NAME_play` runs the game: about 13 frames a second on a turn.

The key, the coins, and the enemies are the 8 sprites of the VIC-II, in the order of the level, with the first frame of the sprite of their type, or a shape of their kind when they have no type. The objects after the eighth are left out. A sprite is twice its size when the object is 2 cells away or closer, and it hides behind a closer wall. The map has at most 16 x 16 cells ([research](dev/research/c64-raycast.md)).

The memory of the export:

| Address | What |
|---|---|
| $0801 to $4FFF | The program, its static RAM, and its stack. |
| $5000 | The map: one byte a cell, 0 for a free cell, else the character of the wall or the door. |
| $5100 | The signs of the ray of each of 256 angles. |
| $5200 to $53FF | The step of each angle on x, then on y. |
| $5400 to $55FF | The angles of the objects (atan). |
| $5600 to $563F | The place on the screen of each angle of the view. |
| $6000 to $67FF | The heights: the top of a wall for a distance, 8 bands of columns. |
| $8000 to $887F | The products f * delta / 16 for the start of a ray. |
| $C000 to $C3FF | The frames of the sprites of the objects, 16 at most. |
| $C400 to $C7FF | The screen, and the sprite pointers at $C7F8. |
| $C800 to $C9FF | The characters: the ceiling, the floor, the edges of a wall, the doors, and the tiles from 32. |
| $CA00 to $CAB9 | The tables of the columns: the angle, the table of heights, and the top and the wall of the last frame of each column, and the rows times 40. |
| $CB00 to $CEFF | The deltas of the rays on x and on y, 2 bytes for each angle. |

## NES

- **Export** writes `build/NAME.nes`: an NROM file with the tiles of each NES tile set and the frames of each NES sprite in its CHR ROM, and `build/chr-map.txt` with the tile number of each frame. Its program is a preview: the first screen of the first NES level, with its 4 color sets and the attribute table of its squares, and the first NES sprite as a metasprite of 2 x 2 tiles at the spawn object.
- **Play** exports and plays the file in the NES machine, Nestopia UE, in the tab: the picture at twice its size, the sound, and the pad on the keys. Click the picture first. The keys are the arrows, X for A, Z for B, Return for Start, and Tab for Select. **Pause** stops the clock of the machine, and **Reset** presses its reset button.

The game script of the NES does not build yet: ztcl has no NES board. [docs/dev/plan.md](dev/plan.md) has what it needs.

![The Game tab playing the NES demo, with the knight in the keep](images/game-light.png)

## The machines

The machine runs one frame when the clock says one is due, at 60.1 frames a second for the NES. The sound goes to the default output of the system on macOS; other systems play the picture with no sound for now. The MCP tool `game` lets the agent play too: it holds buttons for some frames and looks at the screen, or reads a byte of the RAM.
