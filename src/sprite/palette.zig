//! The colors of each target, and the limits of a palette.
//!
//! The C64 has 16 fixed colors. The values are the measurements of the
//! VIC-II by Philip Timmermann ("pepto"), credited in
//! docs/references/README.md.
//!
//! The NES has 64 color numbers, $00 to $3F. The PPU makes a color as an
//! NTSC signal: the low 4 bits pick a phase of the color carrier (the
//! hue) and the high 2 bits a pair of voltage levels (the luma). Hue 0
//! is the high level alone (a gray), hue 13 the low level alone, and
//! hues 14 and 15 are black. For hues 1 to 12 the signal is a square
//! wave between the two levels for 6 of the 12 phases of a cycle. This
//! file decodes that wave as a television does: the mean is Y, and the
//! products with the cosine and the sine of the carrier are I and Q.
//! The levels are the measured voltages of the 2C02 from the NESdev
//! wiki. A real television adds its own tint, so the colors are close
//! but not exact.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Rgb = struct { r: u8, g: u8, b: u8 };

pub const c64 = [16]Rgb{
    .{ .r = 0x00, .g = 0x00, .b = 0x00 }, // black
    .{ .r = 0xff, .g = 0xff, .b = 0xff }, // white
    .{ .r = 0x68, .g = 0x37, .b = 0x2b }, // red
    .{ .r = 0x70, .g = 0xa4, .b = 0xb2 }, // cyan
    .{ .r = 0x6f, .g = 0x3d, .b = 0x86 }, // purple
    .{ .r = 0x58, .g = 0x8d, .b = 0x43 }, // green
    .{ .r = 0x35, .g = 0x28, .b = 0x79 }, // blue
    .{ .r = 0xb8, .g = 0xc7, .b = 0x6f }, // yellow
    .{ .r = 0x6f, .g = 0x4f, .b = 0x25 }, // orange
    .{ .r = 0x43, .g = 0x39, .b = 0x00 }, // brown
    .{ .r = 0x9a, .g = 0x67, .b = 0x59 }, // light red
    .{ .r = 0x44, .g = 0x44, .b = 0x44 }, // dark gray
    .{ .r = 0x6c, .g = 0x6c, .b = 0x6c }, // gray
    .{ .r = 0x9a, .g = 0xd2, .b = 0x84 }, // light green
    .{ .r = 0x6c, .g = 0x5e, .b = 0xb5 }, // light blue
    .{ .r = 0x95, .g = 0x95, .b = 0x95 }, // light gray
};

pub const c64_names = [16][]const u8{ "black", "white", "red", "cyan", "purple", "green", "blue", "yellow", "orange", "brown", "light red", "dark gray", "gray", "light green", "light blue", "light gray" };

const lo_level = [4]f64{ 0.350, 0.518, 0.962, 1.550 };
const hi_level = [4]f64{ 1.094, 1.506, 1.962, 1.962 };
const black_level = 0.518;
const white_level = 1.962;

fn clamp8(v: f64) u8 {
    const x = @round(v * 255.0);
    if (x < 0) return 0;
    if (x > 255) return 255;
    return @intFromFloat(x);
}

/// The color of an NES color number, $00 to $3F.
pub fn nes(n: u8) Rgb {
    const hue: usize = n & 0x0f;
    const luma: usize = (n >> 4) & 3;
    if (hue >= 14) return .{ .r = 0, .g = 0, .b = 0 };
    var hi = hi_level[luma];
    var lo = lo_level[luma];
    if (hue == 0) lo = hi;
    if (hue == 13) hi = lo;
    var y: f64 = 0;
    var i: f64 = 0;
    var q: f64 = 0;
    for (0..12) |p| {
        const v = if ((hue + p) % 12 < 6) hi else lo;
        const s = (v - black_level) / (white_level - black_level);
        // The phase of the carrier at sample p; the offset puts hue 8 near
        // the angle of yellow-orange, as the NES shows it.
        const a = std.math.pi * (@as(f64, @floatFromInt(p)) + 0.5 + 3.0) / 6.0;
        y += s;
        i += s * @cos(a);
        q += s * @sin(a);
    }
    y /= 12;
    i /= 6;
    q /= 6;
    return .{
        .r = clamp8(y + 0.956 * i + 0.621 * q),
        .g = clamp8(y - 0.272 * i - 0.647 * q),
        .b = clamp8(y - 1.106 * i + 1.703 * q),
    };
}

/// The color of an index of a palette of a target, as `#rrggbb`.
pub fn hex(rgb: Rgb, buf: *[7]u8) []const u8 {
    _ = std.fmt.bufPrint(buf, "#{x:0>2}{x:0>2}{x:0>2}", .{ rgb.r, rgb.g, rgb.b }) catch unreachable;
    return buf;
}

test "nes grays and black" {
    const w = nes(0x30);
    try std.testing.expect(w.r > 240 and w.g > 240 and w.b > 240);
    const k = nes(0x0f);
    try std.testing.expectEqual(@as(u8, 0), k.r);
    const g = nes(0x00);
    try std.testing.expect(g.r == g.g and g.g == g.b);
}

test "nes hues differ" {
    const red = nes(0x16);
    const blue = nes(0x12);
    try std.testing.expect(red.r > red.b);
    try std.testing.expect(blue.b > blue.r);
}
