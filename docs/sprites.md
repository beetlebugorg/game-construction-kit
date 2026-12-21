# Sprites

The Sprites tab edits the sprites (`sprites/*.sprite`) and the tile sets (`tilesets/*.tiles`).

![The Sprites tab with a C64 multicolor moth and a selected rectangle](images/sprites-light.png)

The list at the left has each file. The canvas shows one frame, zoomed. The bar above it moves between the frames, and adds, copies, or deletes a frame. The strip at the bottom shows each frame at a small size; click one to edit it. The preview at the right plays the frames: press Play, and set the speed in frames a second in the Speed box.

## The formats of each target

| Format | Size | Colors | On the machine |
|---|---|---|---|
| `c64multi` | 12 x 21, each pixel two wide | 4: the background, mc1 ($D025), the sprite color, mc2 ($D026) | 63 bytes and a pad byte |
| `c64hires` | 24 x 21 | 2: the background, the sprite color | 63 bytes and a pad byte |
| `nes` | a multiple of 8 in each direction | 4 from a palette of 4 NES colors; index 0 is transparent | 16 bytes for each 8 x 8 tile (CHR) |

A tile set has 8 x 8 tiles with 4 colors from the palette of its target, except a C64 character set (below). Each tile has a key, a name, and a solid flag for the levels.

A C64 character set (New, then "C64 character set") is a tile set of real C64 characters: each one is 4 wide pixels by 8 rows, as the C64 shows a multicolor character. Three colors are the same for every character: bg, mc1, and mc2. The fourth, "color RAM", is the color of each character alone. Only colors 0 to 7 are valid there. The editor shows a message when you pick another. A level that uses a character set looks as it will on the C64.

![An NES knight of 2 x 2 tiles, with a selected rectangle](images/tiles-light.png)

The editor enforces the limits of the target. A pixel has an index from 0 to 3 (0 and 1 for hires). A C64 color is one of the 16 colors of the VIC-II, and an NES color is one of the 64 numbers of the PPU. The panel at the right lists each problem of the file, for example a row of the wrong width or a color out of range.

## Tools

| Action | Result |
|---|---|
| Paint, button 1 | Sets pixels to the index of the swatch. |
| Paint, button 3 | Picks the index of a pixel. |
| Select, a drag of button 1 | Selects a rectangle of pixels. |
| A swatch | Picks the index to paint. |
| The color grid | Sets the color of the index of the swatch: a C64 color, or an NES color number. |
| `+` and `-` | Zoom. |

The selection of a rectangle has the file, the frame, the rectangle, and its pixels, so the agent can change exactly that part: "make the wings in this box one pixel wider".
