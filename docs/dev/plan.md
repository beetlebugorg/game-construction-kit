# Plan

The goal: a desktop app for making Commodore 64 and NES games by voice, easy enough for a young child. The whole window is the game: the editors of the sprites, tiles, levels, and sounds, and the game itself. The child clicks a thing and talks to Bit, a small pixel robot; the agent behind Bit changes the game and Bit says what it did ([voice.md](../voice.md)). There is no terminal.

## Decisions

| Decision | Choice | Why |
|---|---|---|
| The toolkit | ztk, pinned in `build.zig.zon` (now ztk main 67a0828f with the fix of its `.paths`, on the ztk branch park/fix-zon-tools; the pin moves to ztk main when the fix lands), with the ztcl of its import table | The terminal pane, the canvases, `ztk::snapshot` for screenshots, and a headless backend for the tests. One ztcl copy avoids two modules of one file. |
| The asset files | Tcl dicts in text, one row of pixels or tiles on a line | The agent and the person edit them with any editor, and a diff shows the change. |
| The models | Zig for bytes and samples, Tcl for the dicts and the queries | One code path for the plots, Play, the export, and the tests (architecture.md). |
| The way to talk | Voice only, through Bit, with a typed line for a computer with no microphone | The owner's decision: a young child talks, and does not type. |
| The agent | `claude -p` with JSON lines, one long session for each project, in the background | No terminal, and the window never waits. |
| The voice backends | Local first: ztcl::speech, then the recognizer of the system, then the cloud only when a grown-up turns it on. For the voice: a local model of ztcl (none yet), the voices of the system, then the cloud. | Works offline after the first download, with our own code first. |
| The link to the agent | MCP over stdio, a server process that calls the window over a loopback socket with a token | The model of dockyard. The agent program starts the server from `.mcp.json`. |
| The selection | A dict from the model of the asset, and its text | The person does not need the name of a part. |
| The license | GPL-3.0-or-later | The owner's decision, so that the Game tab can embed VICE and Nestopia UE. |
| The C64 build | `ztcl c64` (the 6502 subset of Tcl) | The game scripts of the owner use it. |

## Milestone 1: the editors (done)

| Part | State |
|---|---|
| The window | The tabs and the status bar of the selection (the terminal pane of milestone 1 gave its place to Bit). `--headless`, `--dark`, `--agent`, `--demo`. |
| The files | `project.gk` and the asset folders. The watcher reloads a file that changes on the disk. A new folder gets a demo project, `CLAUDE.md`, and `.mcp.json`. |
| Sprites | C64 multicolor and hires, NES tiles of 8 x 8 and metasprites of N x M tiles, tile sets. Paint, pick, select a rectangle, frames, the palette of each target, the problems of a file. |
| Levels | Side scrollers with layers and objects, top-down grids of rooms with exits. The sprites of the objects. Select a tile or an object, paint tiles. |
| Sound | SID and APU models. The parameters with their ranges and meanings, and plots of the waveform, the envelope, the pitch, the filter or the duty, and the output. "Ask the agent", Play, and the selection of a plot or a parameter. |
| Game | The C64 build and a run in the 6502 simulator, through `ztcl c64`. The export of C64 sprites to `ztcl::board::data`. The NES export: an NROM file with the CHR of the tiles and sprites. |
| MCP | `selection`, `project`, `check`, `screenshot`, `open`, `select`, `play`, `build`, `log`, `eval`. |
| Process | Docs, `./dev` with the checks and the land, the release command, the screenshots, the tests. |

## The bar: fluid, fast, and easy for a young child

Each line is a target that a test measures (`src/voice/voice.test.tcl`).

| Target | The test | State |
|---|---|---|
| Bit shows that it hears under 100 ms after the space bar or a click. | `latency-listen` | Passes. |
| The text is back under 1 s after the child stops: the model decodes while the child talks, and the listen ends on a silence that fits the words (no stop button). | `latency-text`: the words of `say` at the speed of the sound into a listen; `./dev voice` for 70 requests | Needs the model in the cache and a release build: a Debug build of the kernels is too slow. |
| The first spoken word under 2 s: Bit says a short "OK, making it longer!" from the request at once, then the answer. | `latency-first-word`, and `./dev voice` | Passes with `say` on macOS. |
| The window never waits: each turn of the agent runs in the background, and the game keeps running. | `agent-turn-fake`: no gap of the event loop over 100 ms during a turn of 1.5 s of a fake agent | See the test. |
| One way to talk: a big Bit (hold or tap) and the space bar. No settings to start. | `latency-listen` and the start of the window | Done. |
| The model downloads in the background at the first launch, not at the first word. | `gk::app::start` | Done. |
| Short, plain, friendly words; no error codes or jargon on the screen or in speech. | `agent-error-plain-words`, `ack-phrases` | Done. The system prompt of the agent asks for it. |
| Big targets; a click selects the thing. Undo is one big button ("Oops!") and the word "undo". | `undo-oops`, `talk-words` | Done. |
| The settings (the backends, the cloud) are behind the grown-ups' menu. | | Done. |
| The colors meet WCAG 2.2 AA in light and dark: text 4.5:1 (body text 7:1), lines, rings, marks, plot lines, and the lights of Bit 3:1. The palette of the C64 and the NES is hardware and is not in the bar. | `./dev check contrast` (the pairs of `gk::theme::pairs`) | Passes, with local overrides of pixel.css of ztk (`gk::theme::fixes`) until ztk changes them. |
| Never color alone: each plot has its dash and its title, the objects of a level have their names, and a problem has the word "problem" or "Oops". The selection and the hover box are black and white, so they show on each color of a game. | The color-blind views (protan, deutan, tritan) of the screenshots | Checked by hand. |

## Voice and Bit (milestone 1b)

| Part | State |
|---|---|
| Bit: the pixel robot, its states, the bubble that fades, the download bar | Done (`src/ui/bit.tcl`). Its picture goes to the owner before the README. |
| Push to talk, the live words, the end of a request by its words, the typed line, the short commands with no agent | Done (`src/voice/talk.tcl`, `endpoint.tcl`, `command.tcl`). [voice-speed.md](voice-speed.md) has the measures. |
| The backends of STT and TTS, their order and settings | Done for ztcl::speech and the voices of the system; the other slots wait (`docs/voice.md`). |
| The agent in the background, one session for each project | Done (`src/agent/agent.tcl`). |
| The drawer of the log, the grown-ups' menu | Done. |
| The recognizer of the system (macOS Speech on the device, Windows) | Needs a binding in ztk or ztcl. |
| A local voice model | A ztcl item is proposed. |
| The voice on Linux | `espeak-ng` as a program when it is installed; a local model of ztcl later. |

## Bit changes itself (milestone 1c)

The child changes Bit's look and voice by talking to Bit, and Bit makes the change through its agent and MCP tools ([docs/avatars.md](../avatars.md)). The editors only show the change, and let a grown-up fine-tune it.

| Step | What | Test |
|---|---|---|
| State | Done. The look has its own window (grown-ups menu, "Bit's look..."), with the paint of the sprite editor, not a tab of the sprite editor: a look has free colors and the mouth layer, which the C64 and NES formats of the sprite editor do not have. | |
| 1. The avatar pack | `avatar.json` + PNGs. Bit's art in `assets/bit/` becomes the built-in pack (CC BY-NC 4.0). `bit.tcl` draws any pack. The check on save: PNG and JSON only, size and color limits, the six states, the mouth layer. | A sample pack loads; a bad pack is refused with its reason; a round trip of save and load gives the same pack. |
| 2. Lip sync | The mouth shape from the phoneme timing of the backend, else from the loudness of the sound that plays (rest, E, A, open by level). | The shape for each level of a test signal. |
| 3. The voice | `voice.json`: the base voice, pitch, speed, and character. The system backends map pitch and speed to their options (`say -r` and `[[pbas]]`, SAPI rate and pitch, `espeak-ng -s -p`); the character effects run on the samples of the engines that give samples. | The options of each backend for a voice. |
| 4. The MCP tools | `avatar get/set/reset`, `voice get/set`, `bit preview`. A change that breaks the rules is refused in plain words. Each change is one undo step. "Go back to normal" resets. | A tool round trip; a refused change; undo of a change. |
| 5. The views | The avatar in the sprite editor (frames, mouth shapes, blink, the anchor) with a live talking preview; the voice editor with sliders and a test line. | The screenshots. |

Decisions: no voice made from a recording of a person (the owner can change this). A changed Bit is saved in the project (`.gamekit/avatar/`, `.gamekit/voice.json`), with an option in the grown-ups' menu to keep it as the default.

## Milestone 2: the game in the window

The Game tab plays the game: the picture of the machine in the tab, the keys and the joystick of the person, and the sound of the machine. Each emulator comes in as a pinned upstream release, built from source by `build.zig`, and stays outside `src/`. A small Zig API in `src/target/c64/` and `src/target/nes/` wraps each one, so the rest of gamekit never sees their code.

### The API of a machine

```zig
pub const Machine = struct {
    pub fn init(gpa, rom_paths) !Machine;
    pub fn load(self, program: []const u8) !void;   // a .prg or a .nes file
    pub fn reset(self) void;
    pub fn frame(self) void;                          // runs one video frame
    pub fn picture(self) Picture;                     // RGBA, width, height
    pub fn audio(self, out: []i16) usize;             // the samples of the last frame
    pub fn input(self, port: u8, state: Pad) void;    // joystick or pad bits
    pub fn key(self, code: u16, down: bool) void;     // C64 keyboard matrix
    pub fn peek(self, addr: u16) u8;                  // for the MCP tools
    pub fn deinit(self) void;
};
```

The Tcl command `gamekit::machine` wraps it. The Game tab shows the picture in a photo image at 50 or 60 frames per second, sends the keys and a pad of the keyboard, and gives the samples to the audio output of ztcl. MCP gets `screenshot editor game`, `peek`, and `press`, so the agent can see and test the running game.

### NES: Nestopia UE

- The source: the release 2.0.0 of https://gitlab.com/jgemu/nestopia (GPL-2.0-or-later), as a `.tar.gz` with its hash in `build.zig.zon`. A newer release replaces it in its own commit.
- Why it: its core (`src/`) is a C++ library with no UI, and a public API (`Nes::Api::Emulator`, `Video`, `Sound`, `Input`, `Machine`, `Cartridge`) made for embedding. It is accurate on the mappers that a new game uses (NROM, UxROM, MMC1, MMC3).
- The build: `build.zig` compiles each `.cpp` of `src/` with the C++ compiler of Zig, in ReleaseFast and with no zlib, as its Makefile does. `-Dnestopia=false` leaves it out. `src/target/nes/nestopia.cpp` is the C API, and `machine.zig` is the Zig side.
- The license: `licenses/nestopia-GPL-2.0.txt`, and a line in `docs/references/README.md`.

### C64: VICE x64sc

- The source: the release 3.10 of VICE (GPL-2.0-or-later), from the files of the project on SourceForge, with its hash in `build.zig.zon`.
- VICE is a program, not a library. It has a headless UI (`--enable-headlessui`) with no window, which is the base of the embed. Its build needs autotools, and files that its scripts make (from `src/arch/headless` and the tables of `src/`). Steps:
  1. A research page `docs/dev/research/vice-embed.md`: the files of x64sc with the headless UI, the generated headers, the hooks of the video output (`video_canvas_refresh` of the headless arch), of the sound output (a sound device of `src/sound`), and of the input (`keyboard_key_pressed`, `joystick_set_value_absolute`).
  2. `build.zig` compiles that list of C files with the C compiler of Zig, and writes the generated headers itself, so the build needs no autotools.
  3. `src/target/c64/vice/arch.c` is the arch layer of gamekit: it keeps the last frame in a buffer, the samples in a ring, and runs the machine one frame at a time. `machine.zig` wraps it.
  4. The ROMs of the C64 (KERNAL, BASIC, characters) come from one folder, not from the program (`docs/dev/research/vice-embed.md`).
- Risk: VICE keeps state in globals, so the program can run one C64 at a time. The tab runs one game at a time, so this is fine.
- The license: `licenses/vice-COPYING.txt`, and a line in `docs/references/README.md`.

### Order and state

| Step | State |
|---|---|
| 1. The `Machine` API (`src/game/machine.zig`) and the fake machine, with the Game tab, its picture, keys, and sound, and the tests on the headless backend | Done. |
| 2. Nestopia UE | Done: the core of the release 2.0.0 of jgemu/nestopia (the maintained core; the GitHub repository of Nestopia UE keeps only the old win32 program), built from source. The NES export writes a preview program, so Play shows the first screen of the level and moves the first sprite. |
| 3. VICE | Done: x64sc of the release 3.10, built from source with no autotools (`src/target/c64/vice/`). Play builds the .prg file and runs it, with the joystick of port 2 and the sound of the SID. The ROMs come from one folder (`docs/dev/research/vice-embed.md`). |
| 4. MCP | Done: the tool `game` (`play`, `pause`, `reset`, `stop`, `press` with a PNG of the screen, `peek`). |
| Sound on Linux and Windows | The output of `src/game/audio.zig` has a device on macOS only (AudioToolbox). ALSA through `dlopen`, and WASAPI, are next. |

## What a ztcl NES board needs

The NES backend of ztcl would make a game script for the NES in Tcl, as `ztcl c64` does for the C64. ztcl has a 6502 core and the boards of the C64. An NES board needs:

1. The 2A03: the 6502 core with no decimal mode.
2. The PPU: 2 KB of name tables, 256 bytes of OAM, the palette RAM, the registers $2000 to $2007 and their latches, OAM DMA ($4014), the vblank NMI, sprite 0 hit, and the 8 sprites of a line. Picture output for a run with a picture.
3. The APU: the two pulse channels, the triangle, the noise, and the DMC, the frame counter, the length counters, and its registers $4000 to $4017. `src/sound/apu.zig` of gamekit is a model of the four first channels to start from.
4. The cartridge: the iNES header (`src/target/nes/ines.zig`), NROM (mapper 0) first, then UxROM and MMC1.
5. The controllers: $4016 and $4017, with the strobe and the shift register.
6. The compiler: `ztcl nes build` that writes a `.nes` file, with the reset, NMI, and IRQ vectors, and the CHR from the export of gamekit.

Until then, the NES export of gamekit writes the CHR, and the game code comes from the agent in 6502 assembly or C, built by a tool of the person.

## First person

gamekit makes 3 types of game: a side scroller, a game of top-down rooms, and a first person game. The first run asks among the 3, with a big picture button for each; the New menu of the Levels tab offers the 3; the README, the guide, and the docs say 3 game types; and each type has a demo starter. The first person demo comes with part 1.

### The level kind `firstperson`

- The map is a grid of cells, `width` x `height`, with one layer `walls`: a row of tile keys for each row of cells, `.` for a free cell. The key of a wall names its texture in the tile set of the level.
- The objects: `spawn` (the start, with `dir`: north, east, south, or west), `door` (a wall cell that opens; `locked` and the `key` it needs), `key`, `enemy`, and `coin`, with the settings of the object types.
- The textures are the tiles of the tile set: 8 x 8 for a C64 character set, 16 x 16 in the preview of other sets, in the colors of the target. The Sprites tab paints them, as it paints the tiles of the other kinds.

### Part 1: the level kind, the editor, the 3D view, and the tests

Done: the level kind, the check, the maze, `gamekit::ray`, the 3D view with the keys and the pick, the level tool actions `maze` and `replace`, the demo Star Maze (`--demo maze`), and the first run with the 3 game types.

| Piece | What |
|---|---|
| The model | `gk::level::new firstperson`, the check (a closed map, one spawn, the doors in a wall line, the keys of the locked doors), `describe` of a wall cell with its face, and the maze maker `gk::level::maze d x y w h key seed` (a depth-first maze with a seed, so a test gets the same maze). |
| The raycaster | `src/level/raycast.zig`, written for gamekit: a DDA walk of the grid for each column, the distance at right angles to the view (no fish eye), the side of the hit, and the column of the texture; the objects as sprites that face the view, behind a depth buffer. `gamekit::ray render` fills an RGBA picture; `gamekit::ray hit` gives the cell and the face under a pixel. Unit tests in Zig. |
| The editor | The map top-down on the left, as the other kinds; the 3D view on the right, at 320 x 200, twice the size. The arrow keys walk and turn in the 3D view; the map shows the place and the view of the camera. A click on a wall in the 3D view selects that cell and its face, as a click on the map does, so "make this red bricks" works in 3D too. |
| Voice | The level tool: `maze` for "make a maze", `place kind door` for "put a door here", and a fill of the `walls` layer with a texture for "make the walls red bricks". The agent paints a new texture with the sprite tools when the set has none. |
| The demo | A C64 starter with a small maze, 4 textures, a key, a locked door, and a coin. |
| Tests | The model and the check, the maze with a seed, the raycaster (a known map, the distance and the cell of the middle column, the hit under a pixel), the editor (walk with the keys, a click in 3D selects the cell), the level tool actions, and the first run with 3 choices. |

### Part 2: the C64 export (done)

The research page [c64-raycast.md](research/c64-raycast.md) has the cycles of the 3 ways in the simulator of `ztcl::c64`. The choice: a raycaster in character mode with 20 columns of 2 characters, 11 frames a second on a turn. Way 1 (turns of 90 degrees) runs at 21 frames a second but turns only by 90 degrees; way 3 (a bitmap) runs at 0.18.

**Export assets** writes `build/level-NAME-c64.tcl` for a first person level (`gk::c64::exportMaze`, `src/target/c64/maze.tcl`): the map, the tables of the rays, the heights, the products, and the characters of the tile set, and the procs `level_NAME_show`, `level_NAME_frame`, `level_NAME_step` (the joystick of port 2), and `level_NAME_play`. On the Star Maze demo a frame of a turn costs 72,887 cycles with the sprites of the objects: 13.5 frames a second, and 79,949 cycles on the map of the research page: 12.3 frames a second (the test `fp-c64-export`). The map has at most 16 x 16 cells. The key, the coins, and the enemies are sprites of the VIC-II, and the doors are cells of the map that open (`src/target/c64/mazethings.tcl`).

The ztcl inside gamekit is older than the `ztcl::board::data` of the export. With `GAMEKIT_ZTCL` set to a newer `ztcl` program, the Game tab and the tests build and run the C64 game with it; the test `fp-c64-export` then runs the view in the simulator and checks the frames a second.

### Part 3: the NES (plan)

The same raycaster runs on the NES: the 6502 subset of `ztcl::c64` has the board `nes`, and the NES has 1,789,773 cycles a second, 1.8 times the C64. The work of the CPU for a frame of the C64 (91,000 cycles) is about 3 frames of the NES (29,780 cycles each): 20 views a second for the CPU. The limit is the PPU.

| Piece | Plan |
|---|---|
| The board | `nes` (NROM): 32 KB of PRG ROM for the code and the tables, 8 KB of CHR ROM for the tiles. The tables of the C64 export (the map, the rays, the products, the heights) go in the PRG ROM with `ztcl::board::data`; the map goes to the RAM when doors open. |
| The tiles | CHR ROM: the ceiling, the floor, 8 tiles for the top of a wall in 1 to 8 pixels, 8 for its bottom, and the wall tiles of the tile set of the level (`ztcl::board::chr`). |
| The draw | The PPU takes writes only in the vblank: about 2,270 cycles, and about 100 bytes of the update list of the NMI handler. A column of the view is 2 tiles wide. A changed column is 2 entries of the update list in the column mode (bit 7 of the count: the address goes up by 32): the rows of the top that changed and their mirror at the bottom, 4 bytes of header each. A turn changes about 100 to 200 bytes: the view takes 1 or 2 vblanks, 15 to 30 views a second. The frame waits for the list to empty before the next view. |
| The colors | An attribute byte gives a color set to an area of 32 x 32 pixels: 2 columns of the view and 4 rows. A view column of 2 tiles shares each attribute byte with its neighbor, so a color set for a wall comes from the nearer of the 2 columns. 4 color sets: color 0 the ceiling for all, then the floor and 2 colors of a wall. A level gets at most 4 wall colors. The attribute bytes of a column change only when its wall changes, through the update list. |
| The size | The map at most 16 x 16, as on the C64. |
| Input | The pad: left and right turn, up and down walk. |
| Tests | The export, then the view in the simulator of the NES (`ztcl::c64::run -board nes -frames N -shots`): the tiles of the middle row, and `work_max` under 2 frames of 29,780 cycles for a turn. |

This part waits for the NES game build of ztcl in gamekit, as the other NES games do.

## Next items

| Item | Notes |
|---|---|
| Animation preview | Done: the Play button of the Sprites tab plays the frames at the speed of the Speed box (`fps`). |
| Undo | One step for each paint or drag, in each editor. |
| C64 character tiles | Done: character sets (`mode chars`) in the Sprites tab, levels drawn from them, and `build/level-NAME-c64.tcl`. |
| NES attribute tables | Done: the 4 color sets of an NES level, the set of each 16 x 16 area (the Colors tool, or by voice), and the preview ROM with them. |
| NES game build | Done with GAMEKIT_ZTCL: Build compiles `build/nes-lib.tcl` (the tiles, the levels with their color sets, the sprites, the tunes, and the sounds) and game.tcl to a `.nes` file with the board `nes` of ztcl, Run runs it in the NES simulator, and Play plays it in Nestopia UE. Lantern Keep has a whole game: 2 screens of rooms, keys, locked doors, and the lantern at the end. When ztk carries a ztcl with `ztcl::nes`, the build works with no variable. |
| Metasprite palettes | A palette for each tile of an NES metasprite. |
| SID music | Done: the Music tab, with tunes of 3 SID voices or 4 APU channels, songs for a mood by voice, and the export of the player for game.tcl. The NES game plays an APU tune with `tune_NAME_tick`. |
| Object types | Done: enemies, coins, doors, and moving platforms with plain settings, a row of buttons under the map, the level tool action `set` for "make the enemy faster", the trip of a moving thing on the map, and the table of the objects in the C64 export. |
| Level tools | Done: Fill, Line, Box, Copy, and Paste in the Levels tab, and the tool `level` for "put 3 coins here". The size of a level: Done, by a drag of the edge or by voice (`level` action resize). |
| Selection of several parts | Done: a drag box of the Select tool, shift and a click, or words ("all the coins"); the row under the map moves and deletes the group and changes its settings, and the level tool has the actions `select`, `move`, and `delete`. |
| Sound from a picture | The agent draws an envelope; gamekit fits the ADSR values. |
| Windows and Linux | Test the window and the terminal pane on each platform. |
