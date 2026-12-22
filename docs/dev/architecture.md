# Architecture

gamekit is one Zig program, `gamekit`. It embeds ztk (the windows and widgets of Tk) and ztcl (the Tcl interpreter), and runs Tcl scripts that are compiled into the program. Each kind of asset has a feature folder in `src/`, and each folder keeps its code in layers.

## The layers

From the bottom to the top. A layer uses only the layers under it.

| Layer | What it is | Rules |
|---|---|---|
| 1. Formats and synthesis (Zig) | The bytes of a sprite of each target, the palettes, the SID and APU models, WAV, iNES. | Pure functions with unit tests. No Tcl, no ztk, no file, no clock. |
| 2. The Zig API | `src/api.zig`: the commands `gamekit::sprite`, `gamekit::palette`, `gamekit::sound` (also `mix`, the notes of a tune), and `gamekit::nes`, which wrap layer 1 for Tcl. | Only conversions of values and errors. |
| 3. Models (Tcl) | `src/project/`, `src/*/model.tcl`, `src/target/*/*.tcl`: the files of a project, the dicts of each asset, the checks, the queries ("what is at this cell"), the text of a selection, the build and the export. | No Tk: the check `layers` finds a Tk command. The MCP server and the tests use the models with no window. |
| 4. Editors (Tcl and Tk) | `src/*/editor.tcl`, `src/game/tab.tcl`, `src/ui/`: the tabs, the canvases, and the window. | An editor reads and writes assets only through its model, and sets the selection through `gk::sel::put`. |
| 5. MCP | `src/mcp/`: the bridge in the window (`bridge.tcl`), and the server of `gamekit --mcp` (`server.tcl`, `tools.tcl`). | The tools call the models and the editors. The server process has the models only, and calls the window for each tool. |

The rule "Zig first" puts each computation of bytes or of samples in layer 1, so the plots, Play, the export, and the tests use one code path. Tcl holds the parts that the person and the agent edit as text: the asset dicts, the checks, and the UI.

## The folders

| Folder | Concern | Files |
|---|---|---|
| `src/` | The program | `main.zig` (flags, the interpreter, the app), `host.zig` (the capabilities, clocks, and sound output of the host), `api.zig` (layer 2), `scripts.zig` (the order of the scripts in the program). |
| `src/project/` | A project | `files.tcl` (paths, reads and writes, the watcher), `selection.tcl` (the selection), `sample.tcl` (the demo projects), `template.tcl` (`CLAUDE.md` and `.mcp.json` of a new project). |
| `src/sprite/` | Sprites and tile sets | `codec.zig`, `palette.zig`, `model.tcl`, `editor.tcl`. |
| `src/level/` | Levels | `model.tcl` (layers, rooms, objects, hit tests), `things.tcl` (the object types and their settings), `firstperson.tcl` (the first person levels: the check, the camera, the maze), `raycast.zig` and `api.zig` (the 3D view, `gamekit::ray`), `editor.tcl`, `thingsui.tcl` (the settings row), `view3d.tcl` (the 3D view beside the map). |
| `src/sound/` | Sounds | `sid.zig`, `apu.zig`, `wav.zig`, `sound.zig` (parse and dispatch), `model.tcl` (parameter tables, play), `editor.tcl`. |
| `src/music/` | Tunes | `model.tcl` (the notes, the moods, the mix with `gamekit::sound mix`, the export to the C64 and the NES), `editor.tcl` (the Music tab). |
| `src/game/` | The Game tab | `machine.zig` (the API of a machine), `fake.zig` (a machine with no emulator, for the tests), `audio.zig` (the ring and the sound output), `api.zig` (the command `gamekit::machine`), `play.tcl` (the loop, the keys, the sound), `tab.tcl`. |
| `src/target/c64/` | The C64 | `build.tcl`: the build and the run through the module `ztcl::c64`, the export of sprites, and the folder of the ROMs. `memory.tcl`: the memory map of the library, with a place for each level and each sprite frame. `maze.tcl` and `mazethings.tcl`: the first person view and its objects. `c64.test.tcl`: each export on the C64 machine, checked on its picture. `machine.zig`: the C64 machine of the Game tab over `vice/arch.c`, the arch layer of gamekit for VICE x64sc (`vice/sources.txt` lists the files of VICE that the build compiles, and `vice/config.h` gives the facts of `configure`). |
| `src/target/nes/` | The NES | `lib.tcl` (the NES library of a project: the CHR, the levels, the sprites, the tunes, and the sounds as procs of the 6502 subset), `things.tcl` (the locked doors, the keys, and the goals of a level in that library), `build.tcl` (the build and the run of game.tcl through `ztcl::nes`), `ines.zig`, `preview.zig` (the preview program), `export.tcl`, `machine.zig` and `nestopia.cpp` (Nestopia UE behind the API of a machine). |
| `src/mcp/` | MCP | `bridge.tcl`, `server.tcl`, `tools.tcl`. |
| `src/ui/` | The window | `app.tcl` (the tabs, the bar of Bit, the status bar), `bit.tcl` (Bit and its bubble), `drawer.tcl` (the log of the turns), `firstrun.tcl` (the first run with Bit, and the 3 game types), `grownups.tcl` (the menu and the voice settings), `scroll.tcl` (a column that scrolls on a short window), `screen.zig` (`gamekit::workarea`, the part of the screen that the window may use), `theme.tcl`. |
| `src/voice/` | The voice | `voice.tcl` (the interface of a backend, the order, the settings), one file for each backend (`stt_speech.tcl`, `stt_system.tcl`, `stt_cloud.tcl`, `tts_ours.tcl`, `tts_system.tcl`, `tts_cloud.tcl`), `fetch.tcl` (the download of a model), `command.tcl` (the short commands that need no agent), `endpoint.tcl` (the silence that ends a request, by its words), `names.tcl` (the names of the project in the words), `talk.tcl` (push to talk and the turn). |
| `src/agent/` | The agent | `agent.tcl` (`claude -p` with JSON lines), `ack.tcl` (the first words of Bit). |
| `src/project/undo.tcl` | Undo | The checkpoints of the files for Oops. |
| `tests/` | The test harness | `run.tcl`. The tests of each area are next to its code: `src/AREA/AREA.test.tcl`, and `src/target/TARGET/TARGET.test.tcl` for a target. The unit tests of Zig are in each `.zig` file. |
| `tools/dev/` | `./dev` | `main.tcl`, `check.tcl`, `land.tcl`, `release.tcl`, `voice.tcl` (the speed and the accuracy of the voice). |
| `tools/release/` | Release programs | `build.tcl`. |
| `tools/docs/` | Screenshots | `shots.tcl`. |
| `tools/research/` | Research measures | `raycast.tcl` and `raycast-way1.tcl` to `raycast-way3.tcl`: the cycles of the ways of a first person view on the C64 (`./dev raycast`). |

Each source file stays under 2,000 lines (the check `size`). A file that grows splits by concern, such as `editor.tcl` into `canvas.tcl` and `panel.tcl`.

## The processes

```text
+-------------------- gamekit (window) --------------------+
| tabs: the editors and the game     models | Zig API      |
| Bit: mic -> ztcl::speech -> text   bridge: 127.0.0.1:PORT|
|      voice <- say / SAPI / espeak        ^               |
+------|-----------------------------------|---------------+
       v (JSON lines on stdin and stdout)  |
   claude -p ----> gamekit --mcp . -- TOKEN + request
                   (models, no window)
   gamekit --fetch-speech MODEL (the first launch: the model)
```

1. The window starts the bridge on a loopback port and writes `.gamekit/bridge` with the port and a random token.
2. The agent program starts `gamekit --mcp .` from `.mcp.json`.
3. The server reads the port and the token, and sends each tool call to the window.
4. The window runs the tool on its models and editors, and answers with text and PNG images.

## The selection

A click in an editor makes a dict: the editor, the file, and the facts of the part (the cell, the layer, the tile, the object, the frame, the pixels, the plot, or the parameter). `gk::sel::put` adds a count, keeps the dict, shows its text in the status bar, writes `.gamekit/selection.txt`, and calls the listeners. `gk::sel::clear` writes the line "nothing is selected" to the file. The tool `selection` returns the text and the dict. The text comes from the model of the asset (`gk::level::describe`, `gk::sprite::describeSel`, `gk::sound::describe`), so the agent and the person read the same words.

## The file watcher

`gk::files::watch` reads the modification time and size of each asset file every 400 ms. A stamp made in the second of the change also has the CRC-32 of the file, because the modification time has whole seconds. A file that the window wrote itself has a known stamp and gives no event. For another change, each editor that shows the file loads it again, and keeps its frame, its zoom, and its view.
