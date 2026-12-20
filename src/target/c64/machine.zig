//! The C64 machine of the Game tab: VICE x64sc through the C API of
//! `vice/arch.c`. A build with `-Dvice=false` has no VICE, and
//! `available` is false.
//!
//! The ROMs come from one folder of the person: the KERNAL, BASIC, and
//! character ROMs (`gk::c64::roms` finds them by the start of their
//! names, `kernal`, `basic`, `chargen`, as in the folder `C64` of VICE).
//! gamekit has no ROM of its own. A program loads into the RAM (no disk drive),
//! and runs.
//!
//! The pad of the API is the joystick of port 2: the arrows, and A for
//! fire. VICE keeps one machine in its globals, so a second `create`
//! fails while one is open, and a new one after a close resets the
//! machine of VICE.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const build_options = @import("build_options");
const machine = @import("../../game/machine.zig");

pub const available = build_options.vice;

const c = if (available) struct {
    extern fn gk_c64_open(kernal: [*:0]const u8, basic: [*:0]const u8, chargen: [*:0]const u8, rate: c_int) c_int;
    extern fn gk_c64_frame(joy: c_int) c_int;
    extern fn gk_c64_load(data: [*]const u8, len: usize) c_int;
    extern fn gk_c64_reset(hard: c_int) void;
    extern fn gk_c64_pixels(w: *c_int, h: *c_int) [*]const u32;
    extern fn gk_c64_samples(n: *c_int) [*]const i16;
    extern fn gk_c64_rate() c_int;
    extern fn gk_c64_peek(addr: c_int) c_int;
} else struct {};

pub const Roms = struct {
    kernal: [:0]const u8,
    basic: [:0]const u8,
    chargen: [:0]const u8,
};

pub const RomError = error{ BadRoms, NoMachine, OutOfMemory };

var open_count: u32 = 0;

pub const C64 = struct {
    gpa: std.mem.Allocator,
    loaded: bool = false,
    n_samples: usize = 0,

    pub fn create(gpa: std.mem.Allocator, roms: Roms, rate_hz: u32) RomError!*C64 {
        if (!available) return error.NoMachine;
        if (open_count > 0) return error.NoMachine;
        switch (c.gk_c64_open(roms.kernal.ptr, roms.basic.ptr, roms.chargen.ptr, @intCast(rate_hz))) {
            0 => {},
            -1 => return error.BadRoms,
            else => return error.NoMachine,
        }
        const m = try gpa.create(C64);
        m.* = .{ .gpa = gpa };
        open_count += 1;
        return m;
    }

    pub fn machine_(m: *C64) machine.Machine {
        return .{ .ptr = m, .vtable = &vtable };
    }

    const vtable: machine.Machine.VTable = .{
        .load = load,
        .reset = reset,
        .frame = frame,
        .picture = picture,
        .samples = samples,
        .peek = peek,
        .rate = rate,
        .fps = fps,
        .deinit = deinit,
    };

    fn self(p: *anyopaque) *C64 {
        return @ptrCast(@alignCast(p));
    }

    fn load(p: *anyopaque, bytes: []const u8) machine.Error!void {
        const m = self(p);
        if (!available) return error.NoMachine;
        if (c.gk_c64_load(bytes.ptr, bytes.len) != 0) return error.BadFile;
        m.loaded = true;
    }

    fn reset(_: *anyopaque, hard: bool) void {
        if (available) c.gk_c64_reset(@intFromBool(hard));
    }

    /// The joystick bits of VICE: up 1, down 2, left 4, right 8, fire 16.
    pub fn joy(pad: machine.Pad) c_int {
        var v: c_int = 0;
        if (pad.up) v |= 1;
        if (pad.down) v |= 2;
        if (pad.left) v |= 4;
        if (pad.right) v |= 8;
        if (pad.a) v |= 16;
        return v;
    }

    fn frame(p: *anyopaque, pads: [2]machine.Pad) void {
        const m = self(p);
        if (!available) return;
        _ = c.gk_c64_frame(joy(pads[0]));
        var n: c_int = 0;
        _ = c.gk_c64_samples(&n);
        m.n_samples = @intCast(n);
    }

    fn picture(_: *anyopaque) machine.Picture {
        if (!available) return .{ .pixels = &.{}, .width = 0, .height = 0 };
        var w: c_int = 0;
        var h: c_int = 0;
        const px = c.gk_c64_pixels(&w, &h);
        const uw: u32 = @intCast(w);
        const uh: u32 = @intCast(h);
        return .{ .pixels = px[0 .. uw * uh], .width = uw, .height = uh };
    }

    fn samples(p: *anyopaque) []const i16 {
        const m = self(p);
        if (!available) return &.{};
        var n: c_int = 0;
        return c.gk_c64_samples(&n)[0..m.n_samples];
    }

    fn peek(_: *anyopaque, addr: u16) u8 {
        if (!available) return 0;
        return @intCast(c.gk_c64_peek(addr) & 0xff);
    }

    fn rate(_: *anyopaque) u32 {
        return if (available) @intCast(c.gk_c64_rate()) else 48000;
    }

    fn fps(_: *anyopaque) f64 {
        // PAL: 985,248 Hz / (63 cycles x 312 lines) = 50.125 frames a second.
        return 985248.0 / (63.0 * 312.0);
    }

    fn deinit(p: *anyopaque) void {
        const m = self(p);
        open_count -= 1;
        m.gpa.destroy(m);
    }
};

test "joystick bits" {
    try std.testing.expectEqual(@as(c_int, 8 | 16), C64.joy(.{ .right = true, .a = true }));
    try std.testing.expectEqual(@as(c_int, 1 | 4), C64.joy(.{ .up = true, .left = true }));
}
