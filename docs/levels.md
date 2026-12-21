# Levels

The Levels tab shows a level as the game draws it: the tiles of each layer from the tile set, and the objects. An object with a `type` that names a sprite, such as `type beetle` and `sprites/beetle.sprite`, shows the first frame of that sprite. Other objects show a box with their kind.

![A side scroller with a selected platform](images/levels-light.png)

## Three game types

- `side`: a side scroller. The map is wide, with layers from the back to the front, and objects: the spawn point, enemies, items, moving platforms, doors, and triggers.
- `topdown`: a grid of rooms, as in a game of rooms and screens. The map is a whole number of rooms. The dashed lines show the rooms, and the arrows show the exits of the `links`.
- `firstperson`: a maze seen from the inside. The map is a grid of walls, and a 3D view beside it shows the maze as the player sees it ([First person](#first-person)).

![A top-down level of four rooms, in the dark scheme, with a selected key](images/rooms-dark.png)

## Point at it

With the Select tool, click a cell. The selection is the object at the cell, or else the tile of the top layer with a tile:

- the file, the level, and the cell (x, y);
- for a tile: the layer, the key, the name of the tile, its solid flag, and the run of the same tile on the row;
- for an object: its id, kind, type, size, and props;
- for a topdown level: the room, the cell in the room, and the exits of the room.

The text under the canvas and the status bar show the selection, and `.gamekit/selection.txt` has it too. Tell the agent what to change: "make this platform longer", "move this enemy to the next room", "this run of grass needs a gap".

The layer buttons limit a click to one layer, and the Objects box turns the objects off for a click.

## Enemies, coins, doors, and platforms

Four kinds of object have settings with plain names. Click one: a row under the map shows each setting with big buttons to change it, and Bit changes them by voice: "make the enemy faster", "make all the coins 50 points", "lock this door".

| Kind | Settings |
|---|---|
| enemy | speed 1 to 5; moves walk, fly, or stay; range 1 to 12 tiles each way |
| coin | points 1 to 100 |
| door | to: the level it goes to; locked no or yes |
| platform | moves still, left-right, or up-down; speed 1 to 5; range 1 to 12 tiles |

An enemy or a platform that moves shows its trip on the map: a dashed line with an arrow at each end. The settings are in the `props` of the object ([formats.md](formats.md)). The C64 export of a level has a table of its objects and a proc that gives the place of a moving thing at each frame ([game.md](game.md)).

![The settings of an enemy under the map](images/things-light.png)

## Several objects at once

With the Select tool, drag a box over the map: the objects in the box are the selection, each with a black and white mark. Shift and a click adds an object to the group, or removes it from the group. Bit picks a group by words: "all the coins", "the enemies".

The row under the map has big buttons for the selection, one object or a group: Left, Right, Up, and Down move it a cell, and Delete removes it. A group of one kind also shows its settings. A setting whose values differ shows "mixed". Bit does the same by voice: "move them up", "take away all the coins", "make the enemies faster". The group is kept inside the map: when one object reaches the edge, the whole group stops.

![Two objects picked with a drag box](images/group-light.png)

## Paint

Click a tile of the strip under the canvas, then click or drag on the map. The tile goes into the layer of the layer buttons, or the front layer with "All layers". The editor writes the file at the end of each drag.

## Fill, Line, Box, Copy, and Paste

These tools use the tile of the strip too, and the same layer as Paint.

- **Fill**: click a cell. Each joined cell with the same tile gets the new tile.
- **Line**: drag from one cell to another.
- **Box**: drag from one corner to the other. The edge of the box gets the tile.
- **Copy**: drag over a box of cells. **Paste**: click a cell, and the copy goes there with its top left on that cell.

You can ask Bit too: click a cell, then say "put 3 coins here" or "fill this with water".

## Colors of an NES level

The NES has 4 color sets for the background, and each square of 2 x 2 tiles uses one of them. All 4 tiles of a square change together, because the attribute table of the NES gives each square one set. Color 0 is the same in every set, because the hardware reads it from one address, $3F00.

Click a set in the row under the map: Set 1, Set 2, Set 3, or Set 4. The Colors tool turns on. Click or drag on the map, and each square under the pointer uses that set. With Colors on, the map shows the squares and the number of the set of each one, in white on black. You can ask Bit too: click a part, then say "make this part blue".

![The Levels tab with the Colors tool on an NES level: the squares of 2 x 2 tiles and the number of the set of each](images/colors-light.png)

## The size of a level

Drag a black and white square at the right edge, the bottom edge, or the corner of the map. The edge goes to the cell under the pointer. New cells are empty. When the map gets smaller, the drag stops at the last thing on the map, so that no object or tile falls off, and the text under the map gives the reason. A topdown level grows and shrinks by whole rooms.

You can ask Bit too: "make the level longer". If a smaller level removes objects or exits, Bit names them and asks first. Bit uses the tool `level` of the MCP server, and each change is one undo step.

## First person

A `firstperson` level has one layer, `walls`: each tile key is a wall, and the tile is its texture. `.` is a free cell. The objects stand in the free cells: the start (`spawn`, with `dir` in its props: north, east, south, or west), doors, keys, enemies, and coins. The edge of the map needs walls all around.

The 3D view beside the map shows the maze from the camera. Click it, then walk with the up and down arrows and turn with the left and right arrows. The map shows the camera as a ring with an arrow. Click a wall in the 3D view, and the selection is that cell and its face, as a click on the map gives: "make this red bricks" works there too.

![The Star Maze demo with its map and its 3D view](images/maze-light.png)

Bit makes a maze ("make a maze"), puts doors and keys ("put a door here"), and changes the walls ("make the walls red bricks"): the level tool actions `maze`, `place`, and `replace` ([mcp.md](mcp.md)). The New menu of the list has First person, a map of 16 x 16 tiles with walls around and a start.

