# MCP tools

`gamekit --mcp FOLDER` is an MCP server on stdin and stdout. The `.mcp.json` of a project starts it for the agent program. The server sends each tool call to the window of the project through the bridge: a loopback TCP port and a token in `.gamekit/bridge`. The window must be open.

| Tool | Arguments | Result |
|---|---|---|
| `selection` | | What the person clicked last: a line of text and a dict with the file, the cell, the layer, the tile, the object, the frame, the pixels, or the plot and the parameter. |
| `project` | | The name, the target, the files of each kind with their count of problems, and the open tab. |
| `check` | `path` | The problems of one asset file, from the checks of the editors. |
| `screenshot` | `editor` | A PNG of the window (the default) or of the tab `sprites`, `levels`, `sound`, or `game`. |
| `open` | `path` | Shows a file in its editor. |
| `select` | `path`, `x`, `y`, and `x1` `y1` `frame` for a sprite, or `param` for a sound | Points at a part for the person, as a click does. |
| `play` | `path` | Plays a sound file. |
| `build` | | Builds the game: for the C64 the .prg file and a run in the simulator. For the NES the .nes file of `game.tcl` and a run in the NES simulator, or the .nes export of the tiles when gamekit has no `ztcl::nes`. |
| `game` | `action`: `play`, `pause`, `reset`, `stop`, `press`, or `peek`; `buttons` and `frames` for `press`; `address` for `peek` | Drives the game in the Game tab. `press` holds the buttons for the frames, with the game one frame at a time, and gives a PNG of the screen of the machine. `peek` gives a byte of the work RAM. |
| `level` | `path`, `action` (`fill`, `line`, `box`, `paste`, `place`, `colors`, `maze`, `replace`, `select`, `move`, `delete`, `set`, or `resize`), `args` | A change of the tiles or the objects of a level, at the cell the person clicked unless `args` has `x` and `y`. `place` puts `n` objects of a `kind` and `type`: "put 3 coins here". `maze` (first person) carves a maze in the box `x y w h` with walls of `key`. `replace` turns each tile `from` (the clicked tile by default) of the layer into `key`: "make the walls red bricks". `select` picks the objects that `which` names, as a drag box does. `move` (`dx`, `dy`) and `delete` act on the objects that `which` names, or on the objects that the person picked. `set` changes one setting of the objects that `which` names (an id, a kind like `coins`, or `all`, and the default is the clicked object), to a `value`, `more`, or `less`, or by `words`: "make the enemy faster" is `{words faster}` ([levels.md](levels.md)). `resize` (`w`, `h`, `left`, `top`) changes the size. When objects fall outside the new map, `resize` does not change the map and names them, unless `force` is 1 ([levels.md](levels.md)). |
| `tune` | `path`, `action` (`make`, `play`, or `export`), `mood`, `chip` | A tune of the Music tab: `make` writes a song for a mood (happy, sad, spooky, fast, or calm) and plays it ([music.md](music.md)). |
| `avatar` | `action`: `get`, `set`, or `reset`; `fields` for `set` | Bit's own look, when the person asks Bit to change itself ([avatars.md](avatars.md)). |
| `voice` | `action`: `get`, `set`, or `reset`; `fields` for `set` | Bit's own voice: the base voice, pitch, speed, and character. |
| `detail` | `level` | The level of your answers: `simple`, `more`, or `expert`. Bit sets it when the person asks for more or less explanation. |
| `undo` | | Puts back the last change, as the Oops button does. Gives what it did. |
| `preview` | `text` | Bit says the text in its look and voice now, and gives a PNG of Bit. |
| `log` | | The messages of the window since the last call. |
| `eval` | `script` | Runs Tcl in the window. Only for a developer: the window must start with `GAMEKIT_MCP_DEV=1` in its environment. The agent of Bit never has it. |

## An example

The person clicks the platform at (19, 8) of `levels/garden-1.level` and types "make this longer". The agent calls `selection`:

```text
levels/garden-1.level: platform #3 3x1 (moves up-down 3 tiles, speed 1 of 5) at (19,8)

editor level
x 19
y 8
what object
object {id 3 kind platform x 18 y 8 w 3 h 1 props {moves up-down range 3 speed 1}}
file levels/garden-1.level
level {Garden 1}
kind side
n 1
```

It changes `w 3` to `w 5` in the file, calls `check`, and calls `screenshot` with `editor levels` to see the result.

## The bridge

A request is a line `TOKEN LENGTH` and LENGTH bytes of UTF-8: a Tcl list of the tool name and a dict of the arguments. The answer is a line `ok LENGTH` or `error LENGTH`, then the bytes: a list of parts, each `text TEXT` or `image BASE64`. The token is 32 hex digits from `/dev/urandom`, made at each start of the window.
