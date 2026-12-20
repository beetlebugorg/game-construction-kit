# Levels

The Levels tab shows a level as the game draws it: the tiles of each layer from the tile set, and the objects. An object with a `type` that names a sprite, such as `type beetle` and `sprites/beetle.sprite`, shows the first frame of that sprite. Other objects show a box with their kind.

![A side scroller with a selected platform](images/levels-light.png)

## Two kinds of level

- `side`: a side scroller. The map is wide, with layers from the back to the front, and objects: the spawn point, enemies, items, moving platforms, doors, and triggers.
- `topdown`: a grid of rooms, as in a game of rooms and screens. The map is a whole number of rooms. The dashed lines show the rooms, and the arrows show the exits of the `links`.

![A top-down level of four rooms, in the dark scheme, with a selected key](images/rooms-dark.png)

## Point at it

With the Select tool, click a cell. The selection is the object at the cell, or else the tile of the top layer with a tile:

- the file, the level, and the cell (x, y);
- for a tile: the layer, the key, the name of the tile, its solid flag, and the run of the same tile on the row;
- for an object: its id, kind, type, size, and props;
- for a topdown level: the room, the cell in the room, and the exits of the room.

The text under the canvas and the status bar show the selection, and `.gamekit/selection.txt` has it too. Tell the agent what to change: "make this platform longer", "move this enemy to the next room", "this run of grass needs a gap".

The layer buttons limit a click to one layer, and the Objects box turns the objects off for a click.

## Paint

Click a tile of the strip under the canvas, then click or drag on the map. The tile goes into the layer of the layer buttons, or the front layer with "All layers". The editor writes the file at the end of each drag.

## Fill, Line, Box, Copy, and Paste

These tools use the tile of the strip too, and the same layer as Paint.

- **Fill**: click a cell. Each joined cell with the same tile gets the new tile.
- **Line**: drag from one cell to another.
- **Box**: drag from one corner to the other. The edge of the box gets the tile.
- **Copy**: drag over a box of cells. **Paste**: click a cell, and the copy goes there with its top left on that cell.

You can ask Bit too: click a cell, then say "put 3 coins here" or "fill this with water".

## The size of a level

Drag a black and white square at the right edge, the bottom edge, or the corner of the map. The edge goes to the cell under the pointer. New cells are empty. When the map gets smaller, the drag stops at the last thing on the map, so nothing falls off, and the text under the map says so. A topdown level grows and shrinks by whole rooms.

You can ask Bit too: "make the level longer". If a smaller level would take away things or exits, Bit tells you which ones and asks first. Bit uses the tool `level` of the MCP server, and each change is one undo step.
