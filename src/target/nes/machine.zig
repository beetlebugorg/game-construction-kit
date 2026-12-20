//! The NES machine of the Game tab: Nestopia UE through the C API of
//! `nestopia.cpp`. A build with `-Dnestopia=false` has no Nestopia, and
//! `available` is false. Nestopia keeps one machine at a time, so
//! `create` fails while another NES machine is open.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const build_options = @import("build_options");
const machine = @import("../../game/machine.zig");

pub const available = build_options.nestopia;

const c = if (available) struct {
    extern fn gk_nes_rate() c_uint;
    extern fn gk_nes_open() c_int;
    extern fn gk_nes_close() void;
    extern fn gk_nes_load(data: [*]const u8, len: usize) c_int;
    extern fn gk_nes_reset(hard: c_int) void;
    extern fn gk_nes_frame(pad0: c_uint, pad1: c_uint) c_uint;
    extern fn gk_nes_pixels() [*]const u32;
    extern fn gk_nes_samples() [*]const i16;
    extern fn gk_nes_peek(addr: c_uint) c_uint;
} else struct {};

pub const width = 256;
pub const height = 240;

var open_count: u32 = 0;

pub const Nes = struct {
    gpa: std.mem.Allocator,
    loaded: bool = false,
    n_samples: usize = 0,

    pub fn create(gpa: std.mem.Allocator) !*Nes {
        if (!available) return error.NoMachine;
        if (open_count > 0) return error.NoMachine;
        if (c.gk_nes_open() == 0) return error.OutOfMemory;
        const n = try gpa.create(Nes);
        n.* = .{ .gpa = gpa };
        open_count += 1;
        return n;
    }

    pub fn machine_(n: *Nes) machine.Machine {
        return .{ .ptr = n, .vtable = &vtable };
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

    fn self(p: *anyopaque) *Nes {
        return @ptrCast(@alignCast(p));
    }

    fn load(p: *anyopaque, bytes: []const u8) machine.Error!void {
        const n = self(p);
        if (!available) return error.NoMachine;
        if (c.gk_nes_load(bytes.ptr, bytes.len) != 0) return error.BadFile;
        n.loaded = true;
        n.n_samples = 0;
    }

    fn reset(_: *anyopaque, hard: bool) void {
        if (available) c.gk_nes_reset(@intFromBool(hard));
    }

    fn frame(p: *anyopaque, pads: [2]machine.Pad) void {
        const n = self(p);
        if (!available or !n.loaded) return;
        n.n_samples = c.gk_nes_frame(@as(u8, @bitCast(pads[0])), @as(u8, @bitCast(pads[1])));
    }

    fn picture(_: *anyopaque) machine.Picture {
        if (!available) return .{ .pixels = &.{}, .width = 0, .height = 0 };
        return .{ .pixels = c.gk_nes_pixels()[0 .. width * height], .width = width, .height = height };
    }

    fn samples(p: *anyopaque) []const i16 {
        const n = self(p);
        if (!available) return &.{};
        return c.gk_nes_samples()[0..n.n_samples];
    }

    fn peek(_: *anyopaque, addr: u16) u8 {
        if (!available) return 0;
        return @truncate(c.gk_nes_peek(addr));
    }

    fn rate(_: *anyopaque) u32 {
        return if (available) c.gk_nes_rate() else 48000;
    }

    fn fps(_: *anyopaque) f64 {
        // NTSC: 1,789,773 / 29,780.5 CPU cycles a frame (NESdev wiki, "Cycle reference chart").
        return 60.0988;
    }

    fn deinit(p: *anyopaque) void {
        const n = self(p);
        if (available) c.gk_nes_close();
        open_count -= 1;
        n.gpa.destroy(n);
    }
};
