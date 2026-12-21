# References

The sources of the facts in the code of gamekit. gamekit copies no code of these sources into `src/`.

| Source | Used in | For |
|---|---|---|
| MOS 6581 SID data sheet (MOS Technology, 1982) | `src/sound/sid.zig` | The attack, decay, and release times, the waveforms, the pulse width, the filter modes, and the registers. |
| The NESdev wiki, "APU", "APU Pulse", "APU Triangle", "APU Noise", "APU Envelope", "APU Sweep", "APU Frame Counter" (https://www.nesdev.org/wiki/) | `src/sound/apu.zig` | The duty sequences, the timer and its frequency, the noise periods of NTSC, the envelope, the sweep, and the frame counter. |
| The NESdev wiki, "NTSC video" and "PPU palettes" | `src/sprite/palette.zig` | The voltage levels of the PPU and the phases of the hues. The code decodes the signal with its own YIQ math. |
| The NESdev wiki, "PPU pattern tables" and "iNES" | `src/sprite/codec.zig`, `src/target/nes/ines.zig` | The two planes of a tile, and the header of a .nes file. |
| Philip Timmermann, "Calculating the color palette of the VIC II" (pepto.de) | `src/sprite/palette.zig` | The RGB values of the 16 colors of the C64. |
| Commodore 64 Programmer's Reference Guide (Commodore, 1982), chapter 3, "Sprite graphics" | `src/sprite/codec.zig` | The bytes of a sprite, the multicolor bit pairs, and the registers $D025 to $D027. |
| ztcl, `docs/modules/c64.md` | `src/target/c64/build.tcl` | The 6502 subset of Tcl, `ztcl c64`, and `ztcl::board::data`. |
| VICE 3.10 (https://vice-emu.sourceforge.io, the release `vice-3.10.tar.gz`, GPL-2.0-or-later) | `build.zig`, `src/target/c64/vice/` | The C64 machine of the Game tab: x64sc, built from the source of the pinned release. `src/target/c64/vice/arch.c` is the arch layer of gamekit in place of four files of the headless UI, written for the headers of VICE; `sources.txt` lists the files that x64sc links, and `config.h` the facts of `configure`. gamekit copies no code of VICE. The license notice is in `licenses/vice-COPYING.txt`. |
| Nestopia UE 2.0.0 (https://gitlab.com/jgemu/nestopia, GPL-2.0-or-later; nes_ntsc by Shay Green, LGPL-2.1-or-later) | `build.zig`, `src/target/nes/nestopia.cpp` | The NES machine of the Game tab. The build compiles the core of the pinned release from source; gamekit calls its public API (`Nes::Api`) and copies no code of it. The license notices are in `licenses/nestopia-*` and `licenses/nes_ntsc-*`. |
| The NESdev wiki, "PPU power up state", "Standard controller", "PPU registers", "PPU OAM" | `src/target/nes/preview.zig` | The start of the PPU, the reads of the pad, and the OAM DMA of the preview program. |
| The NESdev wiki, "PPU registers", "PPU nametables", "PPU attribute tables", "PPU palettes", "PPU OAM", "PPU scrolling", "APU", "APU Length Counter" | `src/target/nes/lib.tcl` | The writes to the PPU with the picture off, the columns of a nametable (the increment of 32), the attribute bytes, the mirror of $3F10, the Y of a sprite, the scroll of 2 nametables, the registers of the 4 channels, and the length counter table. |
| dockyard | `src/main.zig`, `src/mcp/` | The design of a ztk app with a terminal pane and an MCP bridge. Same author. |

The licenses of the code that the build compiles are in `licenses/`: ztk and ztcl (BSD-2-Clause), and the notices of the code that ztcl and ztk include.
