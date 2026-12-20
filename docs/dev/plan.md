# Plan

The goal: a desktop app for making Commodore 64 and NES games with an agent program. The person chats in a terminal pane, and the editors show the assets of the game: sprites, tiles, levels, sounds, and the game itself. A click on a part of an asset tells the agent exactly which part the person means.

## Decisions

| Decision | Choice | Why |
|---|---|---|
| The toolkit | ztk, pinned in `build.zig.zon`, with the ztcl of its import table | The terminal pane, the canvases, `ztk::snapshot` for screenshots, and a headless backend for the tests. One ztcl copy avoids two modules of one file. |
| The asset files | Tcl dicts in text, one row of pixels or tiles on a line | The agent and the person edit them with any editor, and a diff shows the change. |
| The models | Zig for bytes and samples, Tcl for the dicts and the queries | One code path for the plots, Play, the export, and the tests (architecture.md). |
| The link to the agent | MCP over stdio, a server process that calls the window over a loopback socket with a token | The model of dockyard. The agent program starts the server from `.mcp.json`. |
| The selection | A dict from the model of the asset, and its text | The person does not need the name of a part. |
| The license | GPL-3.0-or-later | The owner's decision, so that the Game tab can embed VICE and Nestopia UE. |
| The C64 build | `ztcl c64` (the 6502 subset of Tcl) | The game scripts of the owner use it. |

## Milestone 1: the editors (done)

| Part | State |
|---|---|
| The window | A terminal pane with the agent program, the tabs, and the status bar of the selection. `--headless`, `--dark`, `--agent`, `--demo`. |
| The files | `project.gk` and the asset folders. The watcher reloads a file that changes on the disk. A new folder gets a demo project, `CLAUDE.md`, and `.mcp.json`. |
| Sprites | C64 multicolor and hires, NES tiles of 8 x 8 and metasprites of N x M tiles, tile sets. Paint, pick, select a rectangle, frames, the palette of each target, the problems of a file. |
| Levels | Side scrollers with layers and objects, top-down grids of rooms with exits. The sprites of the objects. Select a tile or an object, paint tiles. |
| Sound | SID and APU models. The parameters with their ranges and meanings, and plots of the waveform, the envelope, the pitch, the filter or the duty, and the output. "Ask the agent", Play, and the selection of a plot or a parameter. |
| Game | The C64 build and a run in the 6502 simulator, through `ztcl c64`. The export of C64 sprites to `ztcl::board::data`. The NES export: an NROM file with the CHR of the tiles and sprites. |
| MCP | `selection`, `project`, `check`, `screenshot`, `open`, `select`, `play`, `build`, `log`, `eval`. |
| Process | Docs, `./dev` with the checks and the land, the release command, the screenshots, the tests. |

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
  3. `src/target/c64/vice.c` is the arch layer of gamekit: it keeps the last frame in a buffer, the samples in a ring, and runs the machine one frame at a time. `machine.zig` wraps it.
  4. The ROMs of the C64 (KERNAL, BASIC, characters) come with VICE in `data/C64`. The program has them from the VICE source, under the same terms as the rest of the VICE release.
- Risk: VICE keeps state in globals, so the program can run one C64 at a time. The tab runs one game at a time, so this is fine.
- The license: `licenses/vice-GPL-2.0.txt`, and a line in `docs/references/README.md`.

### Order and state

| Step | State |
|---|---|
| 1. The `Machine` API (`src/game/machine.zig`) and the fake machine, with the Game tab, its picture, keys, and sound, and the tests on the headless backend | Done. |
| 2. Nestopia UE | Done: the core of the release 2.0.0 of jgemu/nestopia (the maintained core; the GitHub repository of Nestopia UE keeps only the old win32 program), built from source. The NES export writes a preview program, so Play shows the first screen of the level and moves the first sprite. |
| 3. VICE | The research page `docs/dev/research/vice-embed.md` comes first. |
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

## Next items

| Item | Notes |
|---|---|
| Animation preview | Play the frames of a sprite at its `fps`. |
| Undo | One step for each paint or drag, in each editor. |
| C64 character tiles | Tile sets of 4 x 8 multicolor characters, with the color RAM, for C64 levels. |
| NES attribute tables | The palette of each 16 x 16 area of a level, and its limit. |
| Metasprite palettes | A palette for each tile of an NES metasprite. |
| SID music | Three voices, a pattern editor, and the export to the player of the game. |
| Object types | A file of the kinds of objects of a game, with their props and their sprites. |
| Level tools | Fill, rectangle, copy and paste of a region, and the size of a level. |
| Selection of several parts | Shift and click, for "these three enemies". |
| Sound from a picture | The agent draws an envelope; gamekit fits the ADSR values. |
| Windows and Linux | Test the window and the terminal pane on each platform. |
