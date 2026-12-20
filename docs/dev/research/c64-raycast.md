# Research: a first person view on the C64

The question: which way of drawing a first person view runs on the 6502 of the C64 at 10 frames a second or more, when the game script is the 6502 subset of Tcl of `ztcl::c64`? The plan ([plan.md](../plan.md), "First person") names 3 ways. This page gives the cycles that the simulator of `ztcl::c64` counts for each, and the choice.

## How the numbers were measured

- The scripts are in the subset of Tcl that gamekit builds, compiled by `ztcl::c64` and run in its 6502 simulator with `ztcl::c64::run -profile 1`, which counts the cycles of the CPU. The `ztcl` program was a build of ztcl 1.0.0-beta.25; the ztcl inside gamekit is older and has no `ztcl::board::data`.
- The map is 16 x 16 cells: a closed border, a pillar every 4 cells, and a wall of 8 cells in the middle.
- A script runs N frames. The cost of a frame is (cycles of N frames - cycles of 0 frames) / N, so the start and the tables do not count.
- The frames a second are 985,248 / cycles, the clock of a PAL C64. The simulator does not count the cycles that the VIC-II takes on a bad line (40 cycles every 8 lines in character mode): a real C64 has about 4% fewer cycles for the program.
- The tables of each way are made on the host and put in memory with `ztcl::board::data`: no cycles at the start.
- `GAMEKIT_ZTCL=PATH ./dev raycast ?way1 way2 way3?` runs the scripts of `tools/research/` (`raycast.tcl` and one file for each way) and prints the cycles of a frame of each. It needs a `ztcl` program with `ztcl::board::data` in `GAMEKIT_ZTCL`. The player starts in the middle of cell 2, 2, looking east, and N is 8 (1 for way 3). The numbers with "`./dev raycast`" below came from a debug build of ztcl 1.0.0-beta.25 on 2026-12-20. The other numbers came from the first scripts, which the repository does not have.

## The 3 ways

### Way 1: steps of a cell, turns of 90 degrees

The view is a set of blocks of characters, as the dungeon games of the C64 drew them: for each depth from 3 to 0, a block for the wall on the left, on the right, and ahead, drawn with `ztcl::board::fill` (13 cycles a byte). Each step or turn draws the whole screen again.

| Frame | Cycles | Frames a second |
|---|---|---|
| A step or a turn (the whole screen), the first script | 46,526 | 21.2 |
| A turn (`./dev raycast way1`) | 41,648 | 23.7 |
| A step, or a turn at a wall (`./dev raycast way1`) | 30,820 | 32.0 |

### Way 2: a raycaster in character mode

A ray for each column walks the grid (a DDA in units of 1/16 of a cell) to the first wall. The distance, with the fish-eye fix, gives the height of the wall, and the column becomes characters: the ceiling, a character with the top of the wall in 1 to 8 pixels, the wall, a character with the bottom of the wall, and the floor. The angle has 256 steps, and a turn is 4 steps (5.6 degrees).

The first script computed each value with the code of the subset: 3 multiplies of 16 bits a column, and 25 writes a column.

| Version | Turn | Walk | Frames a second (turn / walk) |
|---|---|---|---|
| 40 columns, each value computed, 25 writes a column | 376,522 | | 2.6 |
| 40 columns, tables, only the rows that changed | 160,566 | 113,060 | 6.1 / 8.7 |
| 20 columns of 2 characters, tables, only the rows that changed | 89,186 | 58,568 | 11.0 / 16.8 |
| The export of a first person level, with tables for each multiply of a column (`src/target/c64/maze.tcl`, `./dev raycast way2`) | 79,949 | 66,955 | 12.3 / 14.7 |

The last row is the export that a game uses, on the map of this page: it also changes the color RAM of a column when its wall changes, reads a delta of 2 bytes for each ray, and places the sprites of the objects (none on this map). Its first version cost 108,546 cycles on a turn (9.1 frames a second). The profile of `ztcl::c64::run -profile 1` gave most of the time of a column to the multiplies by a constant (`$c * 2`, `$r * 40`, the band of heights times 256) and to the elements of the arrays of the last top and wall. The column now gets 2C, reads its tables at 2C with `peek` and `peekw`, keeps the last top and wall in bytes at $CA50 and $CA78, and reads the rows times 40 from a table: the screen and the color RAM stay the same byte for byte after 12 turns and after 12 steps. The test `fp-c64-export` keeps this map and the Star Maze under 98,524 cycles on a turn.

The faster versions use tables for each multiply:

- A table of 17 x 128 bytes gives f * delta / 16 for the start of the walk, by the fraction f of the player in the cell. The player's cell, fractions, and the rows of the table come once a frame, not once a column.
- 8 tables of 256 bytes give the top of the wall for a distance, each for a band of columns with the cosine of its angle: the fish-eye fix with no multiply.
- A column keeps the top of its wall from the last frame, and only the rows between the old top and the new one are written, the top half and its mirror in the bottom half.

The first frame draws every row: 100,876 cycles with 20 columns. In the 40-column version, the walk of the rays costs about 20,000 cycles a frame, and the setup of each ray about 1,800 cycles. The 16-bit code of the subset for each `expr`, `peek`, and `poke` is most of the cost.

### Way 3: 80 columns in a bitmap

The same rays for 80 columns, and each column drawn as 2 multicolor pixels in a bitmap: a read, a mask, and a write for each of the 200 lines.

| Frame | Cycles | Frames a second |
|---|---|---|
| 80 columns, 200 lines each, the first script | 5,467,610 | 0.18 |
| 80 columns, 200 lines each (`./dev raycast way3`) | 4,510,658 | 0.22 |

The draw costs 25 times more than in character mode: a bitmap column has 200 bytes to change, a character column 25. Even a draw of only the changed lines stays far under 10 frames a second in this subset.

## The choice

Way 2 with 20 columns of 2 characters: 11 frames a second for a turn and 17 for a step, with smooth turns of 5.6 degrees. Way 1 is faster but turns only by 90 degrees. Way 3 is too slow.

What the choice means for a level:

- The map has at most 16 x 16 cells: a cell is one byte of a table of 256 bytes, and the player's place has 8 bits on each axis.
- A wall cell shows the character of its tile in the C64 character set of the level, in the color of the tile. The color RAM of a column changes only when the wall of the column changes.
- A ray stops after 16 cells at most: the map has a closed border.
- The tables use about 7 KB: the map and the tables of the angles at $5000, the screen at $C400, the characters at $C800, the product table at $8000, and the heights at $6000. The sprites of the objects are at $C000 ([game.md](../../game.md) has the whole map of the memory).

The export (part 2) writes these tables and the procs that draw a frame and read the joystick. On the Star Maze demo, its frame of a turn took 91,263 cycles (10.8 frames a second), 95,812 cycles (10.3 frames a second) with the sprites of the objects, and now 72,887 cycles (13.5 frames a second) with the tables of the columns. On the C64 machine of the Game tab (VICE x64sc), with the bad lines, the loop of `level_maze_step` and `level_maze_frame` draws 33 frames while the joystick holds right for 100 frames of the C64 (2 seconds): 16 frames a second over a turn of 186 degrees (the test `c64-vice-maze`). The simulator test measures the first 8 turns of 4 steps from the start, so the two numbers are for different views. A ray close to an axis has a delta of more than 127 sixteenths, which the product table does not cover: it multiplies, and the table of deltas has 2 bytes for each angle.

## Next

- A wall with a shade on the faces of one axis, with a second character for each tile.
