//! The pixel formats of the sprites and the tiles, and their bytes.
//!
//! A frame in a file is a list of rows. Each row is a string with one
//! character for each pixel: `0` to `3` give the color index, and `.`
//! is index 0. The format fixes the size and the indexes:
//!
//! | Format | Size | Indexes | Bytes |
//! |---|---|---|---|
//! | `c64hires` | 24 x 21 | 0, 1 | 63, and a pad byte: 64 |
//! | `c64multi` | 12 x 21 (each pixel is 2 wide on the screen) | 0 to 3 | 64 |
//! | `c64char` | 4 x 8 (each pixel is 2 wide on the screen) | 0 to 3 | 8 |
//! | `nes` | W x H, each a multiple of 8 | 0 to 3 | 16 for each 8 x 8 tile |
//!
//! A C64 sprite has 3 bytes for each row, the left pixel in the high
//! bit. In multicolor, a pair of bits is one wide pixel: 00 is the
//! background, 01 the color of $D025, 10 the color of the sprite, and 11
//! the color of $D026. The index of a file is the value of the pair.
//!
//! A C64 multicolor character has 1 byte for each row, the left pixel in
//! the high bits: 00 is the background ($D021), 01 the color of $D022,
//! 10 the color of $D023, and 11 the color of the color RAM of its cell.
//!
//! An NES tile has two planes of 8 bytes: plane 0 has bit 0 of each
//! index, plane 1 has bit 1, and the left pixel is the high bit. The
//! tiles of a frame go left to right, then top to bottom, as a
//! metasprite of 8 x 8 sprites lists them.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Format = enum {
    c64hires,
    c64multi,
    c64char,
    nes,

    pub fn parse(text: []const u8) ?Format {
        return std.meta.stringToEnum(Format, text);
    }

    /// The largest color index.
    pub fn maxIndex(f: Format) u8 {
        return if (f == .c64hires) 1 else 3;
    }
};

/// A frame: `rows` strings of `width` characters each.
pub const Frame = struct {
    width: usize,
    rows: []const []const u8,
};

/// One fault of a frame, for the editor and for the agent.
pub const Fault = struct {
    row: usize,
    col: usize,
    text: []const u8,
};

/// The color index of a pixel character, or null.
pub fn indexOf(c: u8) ?u8 {
    return switch (c) {
        '.' => 0,
        '0'...'3' => c - '0',
        else => null,
    };
}

/// The faults of a frame for a format, at most `faults.len`. Gives the
/// count.
pub fn check(f: Format, frame: Frame, faults: []Fault) usize {
    var n: usize = 0;
    const want_w: ?usize = switch (f) {
        .c64hires => 24,
        .c64multi => 12,
        .c64char => 4,
        .nes => null,
    };
    const want_h: ?usize = switch (f) {
        .c64hires, .c64multi => 21,
        .c64char => 8,
        .nes => null,
    };
    if (want_h) |h| if (frame.rows.len != h) {
        if (n < faults.len) faults[n] = .{ .row = 0, .col = 0, .text = "wrong row count" };
        n += 1;
    };
    if (f == .nes and (frame.rows.len == 0 or frame.rows.len % 8 != 0)) {
        if (n < faults.len) faults[n] = .{ .row = 0, .col = 0, .text = "the height is not a multiple of 8" };
        n += 1;
    }
    for (frame.rows, 0..) |row, r| {
        const w = want_w orelse frame.width;
        if (row.len != w) {
            if (n < faults.len) faults[n] = .{ .row = r, .col = 0, .text = "wrong row width" };
            n += 1;
        }
        if (f == .nes and (row.len == 0 or row.len % 8 != 0)) {
            if (n < faults.len) faults[n] = .{ .row = r, .col = 0, .text = "the width is not a multiple of 8" };
            n += 1;
        }
        for (row, 0..) |c, col| {
            const ix = indexOf(c);
            if (ix == null or ix.? > f.maxIndex()) {
                if (n < faults.len) faults[n] = .{ .row = r, .col = col, .text = "color index out of range" };
                n += 1;
            }
        }
    }
    return n;
}

fn pixel(frame: Frame, r: usize, c: usize) u8 {
    if (r >= frame.rows.len) return 0;
    const row = frame.rows[r];
    if (c >= row.len) return 0;
    return indexOf(row[c]) orelse 0;
}

/// The byte count of a frame.
pub fn size(f: Format, frame: Frame) usize {
    return switch (f) {
        .c64hires, .c64multi => 64,
        .c64char => 8,
        .nes => (frame.width / 8) * (frame.rows.len / 8) * 16,
    };
}

/// Writes the bytes of a frame to `out`, which has `size` bytes.
pub fn encode(f: Format, frame: Frame, out: []u8) void {
    @memset(out, 0);
    switch (f) {
        .c64hires => for (0..21) |r| for (0..24) |c| {
            if (pixel(frame, r, c) & 1 != 0) out[r * 3 + c / 8] |= @as(u8, 0x80) >> @intCast(c % 8);
        },
        .c64multi => for (0..21) |r| for (0..12) |c| {
            const v = pixel(frame, r, c) & 3;
            const shift: u3 = @intCast(6 - 2 * (c % 4));
            out[r * 3 + c / 4] |= v << shift;
        },
        .c64char => for (0..8) |r| for (0..4) |c| {
            out[r] |= (pixel(frame, r, c) & 3) << @intCast(6 - 2 * c);
        },
        .nes => {
            const tw = frame.width / 8;
            const th = frame.rows.len / 8;
            for (0..th) |ty| for (0..tw) |tx| {
                const base = (ty * tw + tx) * 16;
                for (0..8) |y| for (0..8) |x| {
                    const v = pixel(frame, ty * 8 + y, tx * 8 + x);
                    const bit = @as(u8, 0x80) >> @intCast(x);
                    if (v & 1 != 0) out[base + y] |= bit;
                    if (v & 2 != 0) out[base + 8 + y] |= bit;
                };
            };
        },
    }
}

/// The rows of the bytes of a frame, as `encode` writes them. `width` is
/// the width of an NES frame in pixels. The rows go in `buf`, one after
/// the other; gives the slice of each row in `rows`.
pub fn decode(f: Format, bytes: []const u8, width: usize, buf: []u8, rows: [][]const u8) usize {
    switch (f) {
        .c64hires, .c64multi => {
            const w: usize = if (f == .c64hires) 24 else 12;
            for (0..21) |r| {
                const row = buf[r * w ..][0..w];
                for (0..w) |c| {
                    const v: u8 = if (f == .c64hires)
                        (bytes[r * 3 + c / 8] >> @intCast(7 - c % 8)) & 1
                    else
                        (bytes[r * 3 + c / 4] >> @intCast(6 - 2 * (c % 4))) & 3;
                    row[c] = '0' + v;
                }
                rows[r] = row;
            }
            return 21;
        },
        .c64char => {
            for (0..8) |r| {
                const row = buf[r * 4 ..][0..4];
                for (0..4) |c| row[c] = '0' + ((bytes[r] >> @intCast(6 - 2 * c)) & 3);
                rows[r] = row;
            }
            return 8;
        },
        .nes => {
            const tw = width / 8;
            const th = bytes.len / 16 / tw;
            const h = th * 8;
            for (0..h) |r| {
                const row = buf[r * width ..][0..width];
                for (0..width) |c| {
                    const base = ((r / 8) * tw + c / 8) * 16;
                    const bit: u3 = @intCast(7 - c % 8);
                    const lo = (bytes[base + r % 8] >> bit) & 1;
                    const hi = (bytes[base + 8 + r % 8] >> bit) & 1;
                    row[c] = '0' + (lo | (hi << 1));
                }
                rows[r] = row;
            }
            return h;
        },
    }
}

test "c64 multicolor round trip" {
    var rows: [21][]const u8 = undefined;
    for (&rows, 0..) |*r, i| r.* = if (i == 0) "012301230123" else "000000000000";
    const frame: Frame = .{ .width = 12, .rows = &rows };
    var faults: [4]Fault = undefined;
    try std.testing.expectEqual(@as(usize, 0), check(.c64multi, frame, &faults));
    var out: [64]u8 = undefined;
    encode(.c64multi, frame, &out);
    try std.testing.expectEqual(@as(u8, 0b00011011), out[0]);
    var buf: [21 * 12]u8 = undefined;
    var back: [21][]const u8 = undefined;
    _ = decode(.c64multi, &out, 12, &buf, &back);
    try std.testing.expectEqualStrings("012301230123", back[0]);
}

test "c64 hires bits" {
    var rows: [21][]const u8 = undefined;
    for (&rows) |*r| r.* = "100000000000000000000001";
    var out: [64]u8 = undefined;
    encode(.c64hires, .{ .width = 24, .rows = &rows }, &out);
    try std.testing.expectEqual(@as(u8, 0x80), out[0]);
    try std.testing.expectEqual(@as(u8, 0x01), out[2]);
    try std.testing.expectEqual(@as(u8, 0), out[63]);
}

test "nes tile planes" {
    const rows = [_][]const u8{ "01230000", "00000000", "00000000", "00000000", "00000000", "00000000", "00000000", "33333333" };
    const frame: Frame = .{ .width = 8, .rows = &rows };
    var out: [16]u8 = undefined;
    encode(.nes, frame, &out);
    try std.testing.expectEqual(@as(u8, 0b01010000), out[0]);
    try std.testing.expectEqual(@as(u8, 0b00110000), out[8]);
    try std.testing.expectEqual(@as(u8, 0xff), out[7]);
    try std.testing.expectEqual(@as(u8, 0xff), out[15]);
    var buf: [64]u8 = undefined;
    var back: [8][]const u8 = undefined;
    _ = decode(.nes, &out, 8, &buf, &back);
    try std.testing.expectEqualStrings("01230000", back[0]);
}

test "faults" {
    const rows = [_][]const u8{ "0120", "9000" };
    var faults: [8]Fault = undefined;
    const n = check(.nes, .{ .width = 4, .rows = &rows }, &faults);
    try std.testing.expect(n >= 3);
}

test "c64 character round trip" {
    const rows = [8][]const u8{ "0123", "3210", "0000", "1111", "2222", "3333", "0303", "1212" };
    const frame: Frame = .{ .width = 4, .rows = &rows };
    var faults: [4]Fault = undefined;
    try std.testing.expectEqual(@as(usize, 0), check(.c64char, frame, &faults));
    var out: [8]u8 = undefined;
    encode(.c64char, frame, &out);
    try std.testing.expectEqual(@as(u8, 0b00011011), out[0]);
    var buf: [32]u8 = undefined;
    var back: [8][]const u8 = undefined;
    try std.testing.expectEqual(@as(usize, 8), decode(.c64char, &out, 4, &buf, &back));
    for (rows, back) |a, b| try std.testing.expectEqualStrings(a, b);
}
