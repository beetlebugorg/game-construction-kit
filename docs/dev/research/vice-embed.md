# Research: VICE x64sc in the Game tab

The goal: the C64 machine of the Game tab (`src/target/c64/machine.zig`) runs x64sc of VICE, with the API of `src/game/machine.zig`: one frame at a time, the picture of the frame, the samples of the frame, the joystick of port 2, and a peek of the RAM.

## Sources

| Source | License | Used for |
|---|---|---|
| VICE 3.10, `vice-3.10.tar.gz` from the files of the project on SourceForge (`releases/`), SHA-256 `8e5bac18cbcb9f192380ad3ef881f8790f5b75c41d7b3da65d831985d864d6d1` | GPL-2.0-or-later | The emulator, built from source. Read for the facts of this page. |
| `README` of VICE 3.10, the section after the license | | The ROMs (below). |
| `src/arch/headless/` of VICE 3.10 | GPL-2.0-or-later | The UI with no window: the hooks of the video, the vsync, and the main loop. |
| `src/sound.c`, `src/arch/shared/sounddrv/` of VICE 3.10 | GPL-2.0-or-later | The table of the sound devices. |
| `src/main.c` of VICE 3.10 | GPL-2.0-or-later | The start and the main loop. |

## What VICE is

VICE is a set of programs, not a library. Each machine is a program (`x64sc` for the C64, cycle exact) that `src/Makefile.am` links from about 40 static libraries of the folders of `src/` and one UI folder of `src/arch/` (`gtk3`, `sdl`, or `headless`). The build is autotools: `configure` writes `src/config.h` from `src/config.h.in` (831 lines), and `make` writes `infocontrib.h` and the header of the SVN version from scripts of `src/buildtools/`.

`--enable-headlessui` builds the UI of `src/arch/headless/`: no window, no sound device of its own, and stubs for each hook of the UI. It is the base of the embed. Its hooks are:

| Hook | File | In the headless UI | In gamekit |
|---|---|---|---|
| `video_canvas_refresh(canvas, xs, ys, xi, yi, w, h)` | `video.c` | Does nothing. | Renders the draw buffer of the canvas to 32-bit pixels (`video_canvas_render`) into the frame of the machine. |
| `video_canvas_set_palette` | `video.c` | Keeps the palette. | The same, and the RGB values for the render. |
| `vsyncarch_presync()` | `vsyncarch.c` | Polls the light pen and the joystick. | Sets the joystick of port 2 from the pad of the frame. |
| `vsyncarch_postsync()` | `vsyncarch.c` | Handles a single frame advance. | Ends the frame: signals the thread of the window, then waits for the next `frame()` call. |
| `main()` | `main.c` | Calls `main_program`, which never returns: `maincpu_mainloop()` runs until the program exits. | No `main`: the machine thread calls `main_program` with the arguments of gamekit. |

## The plan of the embed

1. **The thread.** `maincpu_mainloop()` never returns, so the machine runs on a thread of its own. `frame()` of the API wakes it and waits; `vsyncarch_postsync()` of gamekit stops it at the end of each frame. So the C64 still runs one frame for each call, as Nestopia does. `USE_VICE_THREAD` stays off: the headless UI has no UI thread of its own.
2. **The arch layer of gamekit.** `src/target/c64/vice/` has the files of the arch layer of gamekit in place of `src/arch/headless/`: the hooks above, `archdep` (paths: no home folder, the ROMs from the data folder of gamekit), the keyboard (`keyboard_key_pressed`, `keyboard_key_released` for the keys of the C64), and the sound device. These are our files, GPL-3.0-or-later, built with the headers of VICE.
3. **The sound.** The table `sound_register_devices` of `src/sound.c` takes its devices from `#ifdef`s. The `dummy` device is always there, and `dump` too. gamekit builds with no platform device and adds its own device through the same `sound_register_device` call that each device of `sounddrv/` makes: `init` with the rate of `audio.zig`, `write` into the samples of the frame. A device of our own in the arch folder needs no change of a VICE file.
4. **The build.** `build.zig` compiles the C files of the libraries of `x64sc_libs` (about 1,000 C and C++ files with reSID, from `find src -name '*.c' -o -name '*.cc'` without the gtk3 and sdl folders, then the ones that x64sc does not link) with the C compiler of Zig, and the C++ files of `src/resid/`. It writes `config.h` itself, for each target, from a table in `build.zig`: the same `#define`s as `configure --enable-headlessui --disable-...` on that system. It writes `infocontrib.h` and `svnversion.h` as small fixed files. No autotools step runs.
5. **The test of the build.** A first build runs `configure --enable-headlessui` in a temp folder on macOS and on Linux, and keeps its `config.h` and the list of the object files of `x64sc`: the table of `build.zig` must give the same `#define`s, and the file list the same objects.
6. **The API.** `src/target/c64/vice.c` is the C API of gamekit (as `nestopia.cpp`): open, load a `.prg` (autostart, `autostart_autodetect`), frame, pixels, samples, joystick, peek (`mem_read` of the C64 memory map), reset. `machine.zig` is the Zig side.

## The ROMs

The KERNAL, BASIC, and character ROMs are in `data/C64/` of the source, with the drive ROMs in `data/DRIVES/`. The `README` of VICE says: "The ROM files in the `C128', `C64', `CBM-II', `DRIVES', `PET', `PLUS4' `PRINTER' and `VIC20' directories are Copyright C by Commodore Business Machines." They are not under the GPL of VICE.

The decision of the owner: the program has no ROM in it. gamekit ships no ROM, in the repository or beside the program: the ROMs come at run time from a folder that a grown-up picks in the Grown-ups menu, else from the C64 folder of an installed VICE (`share/vice/C64` of Homebrew or of a Linux package). The check `roms` of `./dev check` fails on a ROM in the tree, and the release build fails on a ROM in a bundle. `gk::c64::romdir` finds the folder, and `gk::c64::roms` finds the files in it by the start of their names (`kernal`, `basic`, `chargen`). The 1541 is off (`-drive8type 0`): a program loads into the RAM, so no drive ROM is needed.

VICE looks for a ROM at `FOLDER/C64/NAME`, and after it reads the KERNAL it loads it again by the name of its revision. So `arch.c` makes a temp folder with a folder `C64` of links to the three files, one link for each name of a KERNAL in `c64rom.h`.

## Traps

- **Globals.** VICE keeps the state of the machine in globals, so a program has one C64. The Game tab has one machine at a time, so this is fine; the API returns `NoMachine` for a second one, as the NES machine does.
- **exit().** VICE calls `exit()` on a fatal error (`log_fatal`, `archdep_vice_exit`). The arch layer of gamekit takes `archdep_vice_exit`, but a `log_fatal` in the core still ends the program. A load of a bad file must not reach one: the API checks the `.prg` first.
- **Resources and files.** VICE reads and writes `vicerc` and other files in the home folder. The arch layer gives a temp folder of gamekit, and the start uses `-default` and `-config` to keep the files of the person out.
- **Time.** The headless `vsync` code sleeps to keep the speed of the machine (`vsync.c`). With the frame handshake, the speed is the speed of the Game tab, and the `Speed` resource is 0 (no limit) so `vsync` never sleeps.
- **Size.** The program grows by the code of x64sc (about 5 MB in a release build of VICE). `-Dvice=false` leaves it out, as `-Dnestopia=false` does.

## Not covered by a document: the tests that measure them

| Question | Test |
|---|---|
| The `#define`s of `config.h` for a headless x64sc on macOS and Linux. | The `configure` run of step 5, kept as a table. |
| The objects that x64sc links. | The link map of `x64sc` (`-Wl,-map` on macOS, `-Wl,-Map` on Linux; `src/Makefile.am` writes it in a debug build). |
| That one `frame()` is one video frame of 312 lines (PAL). | A test that counts the calls of `video_canvas_refresh` and the cycles between two `vsyncarch_postsync`: 19,656 cycles for each PAL frame (63 cycles x 312 lines). |
| The samples of a frame at 48 kHz. | 48000 / 50.125 = 957.6 samples a frame, on average, over 100 frames. |
