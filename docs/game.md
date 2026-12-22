# Game

The Game tab builds the game of the target and runs it.

## C64

- **Build** compiles the game script (`game.tcl`, in the 6502 subset of Tcl of ztcl) to `build/NAME.prg`. Load it on a C64 with `LOAD "NAME",8` and `RUN`.
- **Play** builds the game and runs the .prg file in the C64 machine (VICE x64sc) in the tab. Click the picture for the joystick: the arrow keys, and X to fire. It needs VICE installed and the folder of the C64 ROMs, set in the grown-ups' menu.
- **Run** runs the script in the 6502 simulator of ztcl, and shows the text of the screen, the count of the writes to the SID, and the cycles. The simulator has no picture of the screen yet.
- **Export assets** writes `build/sprites-c64.tcl`: one `ztcl::board::data` line for each frame of each C64 sprite, 64 bytes apart from $C000, with the sprite pointer of each frame for bank 3 of the VIC-II, and the proc `sprite_NAME_show SLOT FRAME X Y`, which shows a frame on one of the 8 sprites of the VIC-II, in the colors of the sprite, at the pixel X Y of the screen. It writes the sprite pointer in the screen at $C400, so a game shows a level first, or selects bank 3 and that screen itself. For each level drawn from a C64 character set, it also writes `build/level-NAME-c64.tcl`: the characters at $C800, the first screen (40 x 25 cells) at $C400, and the proc `level_NAME_show`, which turns on the multicolor characters and fills the color RAM. The file also has `level_NAME_things`, 7 numbers for each object (kind, x, y, moves, speed, range, and the points of a coin or 1 for a locked door), and `level_NAME_where I FRAME`, which sets `level_NAME_x` and `level_NAME_y` to the place of object I at a frame, in pixels. The sprites then have $C000 to $C3FF, 16 frames. For a first person level the file has a raycaster in character mode instead (below).
- **GAMEKIT_ZTCL**: with this variable set to the path of a `ztcl` program, the build and the run of the C64 game use its `ztcl::c64` in place of the one inside gamekit. The export of a first person level needs `ztcl::board::data`, which the ztcl inside gamekit does not have yet.

The build and the run use the module `ztcl::c64` of the ztcl in gamekit. `ztcl::board::poke` and the other commands of memory need a ztcl from 2026-12-20 or later; the ztcl that ztk pins now rejects them with "not a command of the 6502" until ztk moves its pin.

### The C64 library

The build puts the sprites, the levels, the tunes, and the sound effects of the project before `game.tcl`, so the game calls their procs with no paste. A game shows one level at a time, and `level_NAME_show` changes to another level.

- A level that is alone in the project has the characters at $C800 and the screen at $C400, as above.
- With more than one level, each level is in the RAM of the program, from $BFFF down to $5000, and `level_NAME_show` copies it to $C800 and $C400 and turns off the sprites of the level before. A second show of a first person level goes on from the place where the player left it. The map of a first person level has its own address, and the levels share one copy of the tables. One first person level has about 11 KB of code and two have about 20 KB: the message of Build says when the code and the levels do not fit.
- A sprite picture that more than one level shows has one frame. The sprites and the levels have 16 frames in all.
- When `game.tcl` has a paste of a sprite or a level, the library leaves out that one and still has the others, at addresses that are clear of the `ztcl::board::data` lines of `game.tcl`.

Build shows a line for each part that did not go in. The files of **Export assets** have the same text as the library of a `game.tcl` with no paste and no data lines.

### The first person view on the C64

The file of a first person level has the map, the tables of the rays, the characters of the tile set, and the objects, with these procs:

- `level_NAME_show` shows the view, and `level_NAME_frame` draws it again.
- `level_NAME_step` reads the joystick of port 2: left and right turn, up and down walk. A walk into a door opens it. A locked door (red) opens only after the key. An open door is green.
- `level_NAME_things` moves the enemies and picks up a key or a coin under the player: `level_NAME_key` becomes 1, and `level_NAME_score` grows by the points of the coin. An enemy that meets the player sends the player back to the start.
- `level_NAME_sprites` places the sprites of the objects in the view.
- `level_NAME_play` runs the game: about 13 frames a second on a turn.

The key, the coins, and the enemies are the 8 sprites of the VIC-II, in the order of the level, with the first frame of the sprite of their type, or a shape of their kind when they have no type. The objects after the eighth are left out. A sprite is twice its size when the object is 2 cells away or closer, and it hides behind a closer wall. The map has at most 16 x 16 cells ([research](dev/research/c64-raycast.md)).

The memory of a level that is alone in the project:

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

- **Build** compiles the game script (`game.tcl`) to `build/NAME.nes` with the board `nes` of ztcl (NROM: 32 KB of PRG ROM and 8 KB of CHR ROM). The build first writes the NES library of the project, `build/nes-lib.tcl`, and puts it before the game script, so the script calls the procs of the levels, the sprites, the tunes, and the sounds. An error names its line in `game.tcl` or in `build/nes-lib.tcl`.
- **Run** runs the game in the NES simulator of ztcl for 120 frames, and gives the most work of a frame in cycles (a frame has 29,780), the late frames, and the count of the writes to the APU. It keeps the last frame as `build/frame-119.png`.
- **Export** writes `build/nes-lib.tcl` and `build/chr-map.txt`, the CHR number of each tile and frame.
- **Play** builds the game and plays the file in the NES machine, Nestopia UE, in the tab: the picture at twice its size, the sound, and the pad on the keys. Click the picture first. The keys are the arrows, X for A, Z for B, Return for Start, and Tab or the right Shift for Select. **Pause** stops the clock of the machine, and a second press (**Go on**) runs it again from the same place. **Reset** presses its reset button.

The demo Lantern Keep has a whole game in its script. The knight walks the keep with the pad, the walls stop it, and its tune plays. The keep has 2 screens of 2 x 2 rooms. A key opens a locked door, and the lantern in the last room ends the game. Start then plays it again. The keys, the locked doors, and the lantern are objects of the level, so a change in the Levels tab changes the game.

The build needs the module `ztcl::nes`. The ztcl inside gamekit does not have it yet: set **GAMEKIT_ZTCL** to the path of a `ztcl` program from 2026-12-20 or later. With no `ztcl::nes`, Build and Run are off, and Export and Play use a preview program in place of the game: the first screen of the first NES level, and the first NES sprite on the pad.

### The procs of the NES library

NAME is the name of the file of the asset, with `_` in place of other characters.

| Proc | What it does |
|---|---|
| `nes_wait` | Waits for the next frame. Call it once at the end of each frame of the game. |
| `nes_pad` | The buttons of pad 1: A 128, B 64, Select 32, Start 16, Up 8, Down 4, Left 2, Right 1. |
| `level_NAME_show S` | A topdown level: shows screen S. A screen is the rooms that fit in 32 x 30 tiles: 2 x 2 rooms of 16 x 11. `level_NAME_ox` and `level_NAME_oy` are the pixel of the level at the top left of the screen, and `level_NAME_screenAt X Y` gives the screen of a pixel. |
| `level_NAME_show X` | A side level: shows the level from pixel X. |
| `level_NAME_scroll X` | A side level: scrolls to pixel X, and gives the scroll it set. In each frame it writes one column of tiles that comes near the screen, so the scroll goes at most 8 pixels a frame. The level shows from row `level_NAME_top` (in pixels) of the screen. |
| `level_NAME_tile X Y`, `level_NAME_solid X Y` | The CHR number of the tile at pixel X Y of the level (-1 outside), and 1 when it is solid. A pixel outside the map is solid, except below the map. |
| `level_NAME_doorAt X Y` | A topdown level: the number of the shut locked door at pixel X Y of the level, else -1. A locked door is a door object with `locked yes`. Its cells are solid while it is shut. A level has at most 15 of them, with at most 16 tiles each. |
| `level_NAME_open N` | Opens locked door N: its cells get the floor tile, the one that most of the free cells have. It gives 1, or 0 when the door is open already. The door stays open when the screen changes. A write of 0 to the global `level_NAME_opened` shuts all the doors, before `level_NAME_show`. |
| `level_NAME_keys`, `level_NAME_key N` | The count of the keys (objects with the kind or the type `key`), and a proc that sets `level_NAME_x` and `level_NAME_y` to the pixel of key N. |
| `level_NAME_goals`, `level_NAME_goal N` | The same for the goals: objects with the kind or the type `goal`. |
| `level_NAME_things`, `level_NAME_where I FRAME` | The objects of the level and the place of a moving object, as in the C64 export. `level_NAME_spawnx` and `level_NAME_spawny` are the pixel of the spawn. |
| `sprite_NAME_show SLOT FRAME X Y FLIP` | Shows a frame of the sprite at pixel X Y of the screen, with the hardware sprites from SLOT (0 to 63): one for each 8 x 8 tile of the frame. FLIP 1 turns it to face left. |
| `sprite_hide SLOT COUNT` | Hides COUNT hardware sprites from SLOT. |
| `tune_NAME_start`, `tune_NAME_tick`, `tune_NAME_stop` | An APU tune: call `tick` once in each frame. The tune plays in a loop. |
| `sound_NAME_play` | An APU sound: it starts on its channel, and a note of a tune on that channel stops it. |

### The memory of the NES game

| Part | Use |
|---|---|
| CHR $0000 to $0FFF | The background: tile 0 is empty, then the tiles of each NES tile set. 255 tiles at most. |
| CHR $1000 to $1FFF | The sprites: the frames of each NES sprite, 8 x 8 tiles from left to right and top to bottom. 256 tiles at most. The sprites get the 4 color sets of the sprites in turn. |
| PRG $8000 up | The code of the game script and of the library. |
| PRG down from $FFD1 | The data: the solid flag of each background tile, then for each level its map (a column of tiles after the other), its screens or the attribute bytes of its columns, and its 32 colors, then the steps of each tune. |
| RAM | As in the board `nes` of ztcl: $00 to $09 for the handler of the NMI (`frame`, `ready`, `pad`, `ctrl`, `mask`, the scroll), $0200 the shadow OAM, $0300 the update list, and $0380 to $07FF the globals and the stack. |

![The Game tab playing the NES demo, with the knight in the keep](images/game-light.png)

## The machines

The machine runs one frame when the clock signals that a frame is due, at 60.1 frames a second for the NES. On macOS, the sound goes to the default output of the system. Other systems play the picture with no sound for now. The MCP tool `game` lets the agent play too: it holds buttons for some frames and looks at the screen, or reads a byte of the RAM.
