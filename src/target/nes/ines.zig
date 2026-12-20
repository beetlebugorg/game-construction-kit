//! The .nes file (iNES) of an NROM game: a header of 16 bytes, the PRG
//! ROM, and the CHR ROM.
//!
//! NES has no game backend yet (docs/dev/plan.md). The export writes the
//! tiles of the project into the CHR ROM, and a PRG ROM of 16 KB whose
//! code only stops the CPU in a loop: `SEI`, `CLD`, `JMP *`. The NMI,
//! reset, and IRQ vectors point at that code. The file loads in an
//! emulator and shows the CHR data in its viewer of the pattern tables.
//!
//! The header: "NES" and $1A, the count of 16 KB PRG banks, the count of
//! 8 KB CHR banks, flags 6 (bit 0: vertical mirroring; the high nibble:
//! the low nibble of the mapper), flags 7 (the high nibble of the
//! mapper), and zeros. NROM is mapper 0.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Mirroring = enum { horizontal, vertical };

pub fn header(prg_banks: u8, chr_banks: u8, mapper: u8, mirroring: Mirroring) [16]u8 {
    var h: [16]u8 = @splat(0);
    @memcpy(h[0..4], "NES\x1a");
    h[4] = prg_banks;
    h[5] = chr_banks;
    h[6] = ((mapper & 0x0f) << 4) | @as(u8, if (mirroring == .vertical) 1 else 0);
    h[7] = mapper & 0xf0;
    return h;
}

/// The bytes of a .nes file with one 16 KB PRG bank of the stop loop and
/// one 8 KB CHR bank of `chr` (padded with zeros, cut at 8 KB).
pub fn stubRom(a: std.mem.Allocator, chr: []const u8) ![]u8 {
    const out = try a.alloc(u8, 16 + 16384 + 8192);
    @memset(out, 0);
    @memcpy(out[0..16], &header(1, 1, 0, .vertical));
    const prg = out[16..][0..16384];
    @memset(prg, 0xea);
    // $C000: SEI; CLD; JMP $C002. The bank is mirrored at $8000 and $C000.
    @memcpy(prg[0..5], &[_]u8{ 0x78, 0xd8, 0x4c, 0x02, 0xc0 });
    // $FFFA: NMI, reset, and IRQ, each $C000.
    @memcpy(prg[0x3ffa..0x4000], &[_]u8{ 0x00, 0xc0, 0x00, 0xc0, 0x00, 0xc0 });
    const n = @min(chr.len, 8192);
    @memcpy(out[16 + 16384 ..][0..n], chr[0..n]);
    return out;
}

test "header and vectors" {
    const rom = try stubRom(std.testing.allocator, &.{ 1, 2, 3 });
    defer std.testing.allocator.free(rom);
    try std.testing.expectEqualStrings("NES\x1a", rom[0..4]);
    try std.testing.expectEqual(@as(u8, 1), rom[4]);
    try std.testing.expectEqual(@as(u8, 0xc0), rom[16 + 0x3ffd]);
    try std.testing.expectEqual(@as(u8, 3), rom[16 + 16384 + 2]);
}
