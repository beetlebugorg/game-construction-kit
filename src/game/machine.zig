//! The machine of the Game tab: one API over each emulator that runs a
//! game in the window. A machine runs one video frame at a time; after
//! each frame it gives the picture of the frame and the sound samples
//! of the frame, and it takes the state of the pads before the frame.
//!
//! | Kind | Code | What it is |
//! |---|---|---|
//! | `fake` | `fake.zig` | A test pattern and a tone, for the tests and for a build with no emulator. |
//! | `nes` | `target/nes/machine.zig` | Nestopia UE. |
//! | `c64` | `target/c64/machine.zig` | VICE x64sc (milestone 2, after the research of docs/dev/plan.md). |
//!
//! A picture is 0x00RRGGBB words, row after row. The sound is 16-bit
//! mono at `rate()` samples a second. A pad is the 8 bits of `Pad`, the
//! order of the controller of the NES; the C64 maps them to a joystick
//! (the directions and the fire button A).
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Pad = packed struct(u8) {
    a: bool = false,
    b: bool = false,
    select: bool = false,
    start: bool = false,
    up: bool = false,
    down: bool = false,
    left: bool = false,
    right: bool = false,

    /// The bit of a button name, or null.
    pub fn bit(name: []const u8) ?u8 {
        const names = [_][]const u8{ "a", "b", "select", "start", "up", "down", "left", "right" };
        for (names, 0..) |n, i| {
            if (std.mem.eql(u8, n, name)) return @as(u8, 1) << @intCast(i);
        }
        return null;
    }
};

pub const Picture = struct {
    pixels: []const u32,
    width: u32,
    height: u32,
};

pub const Error = error{ BadFile, NoMachine, OutOfMemory };

pub const Machine = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        load: *const fn (*anyopaque, []const u8) Error!void,
        reset: *const fn (*anyopaque, bool) void,
        frame: *const fn (*anyopaque, [2]Pad) void,
        picture: *const fn (*anyopaque) Picture,
        samples: *const fn (*anyopaque) []const i16,
        peek: *const fn (*anyopaque, u16) u8,
        rate: *const fn (*anyopaque) u32,
        fps: *const fn (*anyopaque) f64,
        deinit: *const fn (*anyopaque) void,
    };

    pub fn load(m: Machine, bytes: []const u8) Error!void {
        return m.vtable.load(m.ptr, bytes);
    }
    pub fn reset(m: Machine, hard: bool) void {
        m.vtable.reset(m.ptr, hard);
    }
    pub fn frame(m: Machine, pads: [2]Pad) void {
        m.vtable.frame(m.ptr, pads);
    }
    pub fn picture(m: Machine) Picture {
        return m.vtable.picture(m.ptr);
    }
    pub fn samples(m: Machine) []const i16 {
        return m.vtable.samples(m.ptr);
    }
    pub fn peek(m: Machine, addr: u16) u8 {
        return m.vtable.peek(m.ptr, addr);
    }
    pub fn rate(m: Machine) u32 {
        return m.vtable.rate(m.ptr);
    }
    pub fn fps(m: Machine) f64 {
        return m.vtable.fps(m.ptr);
    }
    pub fn deinit(m: Machine) void {
        m.vtable.deinit(m.ptr);
    }
};

/// Scales a picture by a whole number into RGBA bytes, for a photo:
/// each pixel becomes `scale` by `scale` pixels. `out` holds
/// `width * scale * height * scale * 4` bytes.
pub fn scaleRgba(p: Picture, scale: u32, out: []u8) void {
    scaleRgbaTo(p, p.width * scale, p.height * scale, out);
}

/// Scales a picture to W by H RGBA pixels: each output pixel takes the
/// nearest pixel of the picture.
pub fn scaleRgbaTo(p: Picture, w: u32, h: u32, out: []u8) void {
    var y: u32 = 0;
    while (y < h) : (y += 1) {
        const sy: usize = @as(usize, y) * p.height / h;
        const src = p.pixels[sy * p.width ..][0..p.width];
        const row = out[y * w * 4 ..][0 .. w * 4];
        for (0..w) |x| {
            const c = src[x * p.width / w];
            row[x * 4 + 0] = @truncate(c >> 16);
            row[x * 4 + 1] = @truncate(c >> 8);
            row[x * 4 + 2] = @truncate(c);
            row[x * 4 + 3] = 0xff;
        }
    }
}

/// The FNV-1a hash of the pixels of a picture, for the tests.
pub fn checksum(p: Picture) u32 {
    var h: u32 = 0x811c9dc5;
    for (p.pixels) |px| {
        h ^= px & 0xffffff;
        h *%= 0x01000193;
    }
    return h;
}

test "a pad bit of each name" {
    try std.testing.expectEqual(@as(?u8, 1), Pad.bit("a"));
    try std.testing.expectEqual(@as(?u8, 0x80), Pad.bit("right"));
    try std.testing.expectEqual(@as(?u8, null), Pad.bit("turbo"));
    const p: Pad = @bitCast(@as(u8, 0x18));
    try std.testing.expect(p.start and p.up and !p.a);
}

test "scale a picture by 2" {
    const px = [_]u32{ 0x112233, 0x445566 };
    var out: [2 * 2 * 1 * 2 * 4]u8 = undefined;
    scaleRgba(.{ .pixels = &px, .width = 2, .height = 1 }, 2, &out);
    try std.testing.expectEqualSlices(u8, &.{ 0x11, 0x22, 0x33, 0xff, 0x11, 0x22, 0x33, 0xff, 0x44, 0x55, 0x66, 0xff, 0x44, 0x55, 0x66, 0xff }, out[0..16]);
    try std.testing.expectEqualSlices(u8, out[0..16], out[16..32]);
}
