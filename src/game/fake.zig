//! The fake machine: a machine with no emulator, for the tests of the
//! Game tab and for a program built with no emulator. Its picture is
//! 256 x 240 bars of 8 colors that move one pixel to the left at each
//! frame, with a square of 16 x 16 that the pad moves (the directions)
//! and that turns white while A is down. Its sound is a square wave of
//! 440 Hz at 48 kHz, which B silences. `load` takes any bytes; byte 0,
//! when there is one, is the start x of the square.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const machine = @import("machine.zig");

pub const width = 256;
pub const height = 240;
const rate = 48000;
const samples_per_frame = rate / 60;

pub const Fake = struct {
    gpa: std.mem.Allocator,
    pixels: [width * height]u32 = undefined,
    audio: [samples_per_frame]i16 = undefined,
    frames: u64 = 0,
    phase: u32 = 0,
    x: i32 = 120,
    y: i32 = 112,
    ram: [2048]u8 = @splat(0),

    pub fn create(gpa: std.mem.Allocator) !*Fake {
        const f = try gpa.create(Fake);
        f.* = .{ .gpa = gpa };
        f.draw(.{});
        return f;
    }

    pub fn machine_(f: *Fake) machine.Machine {
        return .{ .ptr = f, .vtable = &vtable };
    }

    const vtable: machine.Machine.VTable = .{
        .load = load,
        .reset = reset,
        .frame = frame,
        .picture = picture,
        .samples = samples,
        .peek = peek,
        .rate = rateOf,
        .fps = fps,
        .deinit = deinit,
    };

    fn self(p: *anyopaque) *Fake {
        return @ptrCast(@alignCast(p));
    }

    fn load(p: *anyopaque, bytes: []const u8) machine.Error!void {
        const f = self(p);
        f.frames = 0;
        f.x = std.math.clamp(@as(i32, if (bytes.len > 0) bytes[0] else 120), 0, width - 16);
        f.y = 112;
        f.draw(.{});
    }

    fn reset(p: *anyopaque, _: bool) void {
        const f = self(p);
        f.frames = 0;
        f.x = 120;
        f.y = 112;
    }

    fn frame(p: *anyopaque, pads: [2]machine.Pad) void {
        const f = self(p);
        const pad = pads[0];
        if (pad.left) f.x -= 2;
        if (pad.right) f.x += 2;
        if (pad.up) f.y -= 2;
        if (pad.down) f.y += 2;
        f.x = std.math.clamp(f.x, 0, width - 16);
        f.y = std.math.clamp(f.y, 0, height - 16);
        f.frames += 1;
        f.ram[0] = @intCast(f.x);
        f.ram[1] = @intCast(f.y);
        f.ram[2] = @truncate(f.frames);
        f.draw(pad);
        // A square wave of 440 Hz: the half period is 48000 / 880 samples.
        for (&f.audio) |*s| {
            s.* = if (pad.b) 0 else if ((@as(u64, f.phase) * 880 / rate) % 2 == 0) 4000 else -4000;
            // 2 * rate samples hold 1760 half periods, a whole number, so the wrap keeps the wave.
            f.phase = (f.phase + 1) % (2 * rate);
        }
    }

    fn draw(f: *Fake, pad: machine.Pad) void {
        const bars = [_]u32{ 0xffffff, 0xffff00, 0x00ffff, 0x00ff00, 0xff00ff, 0xff0000, 0x0000ff, 0x000000 };
        for (0..height) |y| {
            for (0..width) |x| {
                const shifted = (x + @as(usize, @truncate(f.frames))) % width;
                f.pixels[y * width + x] = bars[shifted / 32];
            }
        }
        const color: u32 = if (pad.a) 0xffffff else 0x202020;
        for (0..16) |dy| {
            for (0..16) |dx| {
                const px: usize = @intCast(f.x + @as(i32, @intCast(dx)));
                const py: usize = @intCast(f.y + @as(i32, @intCast(dy)));
                f.pixels[py * width + px] = color;
            }
        }
    }

    fn picture(p: *anyopaque) machine.Picture {
        const f = self(p);
        return .{ .pixels = &f.pixels, .width = width, .height = height };
    }

    fn samples(p: *anyopaque) []const i16 {
        const f = self(p);
        return if (f.frames == 0) &.{} else &f.audio;
    }

    fn peek(p: *anyopaque, addr: u16) u8 {
        return self(p).ram[addr & 0x7ff];
    }

    fn rateOf(_: *anyopaque) u32 {
        return rate;
    }

    fn fps(_: *anyopaque) f64 {
        return 60;
    }

    fn deinit(p: *anyopaque) void {
        const f = self(p);
        f.gpa.destroy(f);
    }
};

test "the fake machine moves its square with the pad" {
    const f = try Fake.create(std.testing.allocator);
    const m = f.machine_();
    defer m.deinit();
    try m.load(&.{100});
    m.frame(.{ .{ .right = true }, .{} });
    try std.testing.expectEqual(@as(u8, 102), m.peek(0));
    try std.testing.expectEqual(@as(usize, 800), m.samples().len);
    const pic = m.picture();
    try std.testing.expectEqual(@as(u32, 0x202020), pic.pixels[112 * width + 102]);
    m.frame(.{ .{ .a = true, .b = true }, .{} });
    try std.testing.expectEqual(@as(u32, 0xffffff), m.picture().pixels[112 * width + 102]);
    try std.testing.expectEqual(@as(i16, 0), m.samples()[0]);
}

test "the fake machine keeps its sound wave after a long run" {
    const f = try Fake.create(std.testing.allocator);
    const m = f.machine_();
    defer m.deinit();
    f.phase = std.math.maxInt(u32) - 10;
    m.frame(.{ .{}, .{} });
    try std.testing.expectEqual(@as(i16, 4000), m.samples()[0]);
    try std.testing.expect(f.phase < 2 * rate);
}

test "load keeps the square inside the picture" {
    const f = try Fake.create(std.testing.allocator);
    const m = f.machine_();
    defer m.deinit();
    try m.load(&.{255});
    const pic = m.picture();
    try std.testing.expectEqual(@as(u32, 0x202020), pic.pixels[112 * width + 240]);
    try std.testing.expectEqual(@as(u32, 0x202020), pic.pixels[112 * width + 255]);
    // Row 113 starts with the first bar, white, and no square reaches it.
    try std.testing.expectEqual(@as(u32, 0xffffff), pic.pixels[113 * width]);
}
