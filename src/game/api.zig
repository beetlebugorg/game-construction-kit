//! The Tcl command `gamekit::machine` of the Game tab: one machine at a
//! a time (`machine.zig`), its pads, its picture in a photo image, and
//! its sound in the output of `audio.zig`.
//!
//! | Subcommand | Result |
//! |---|---|
//! | `open fake\|nes` | Makes the machine, after a close of the last one. |
//! | `open c64 KERNAL BASIC CHARGEN` | The C64 machine (VICE x64sc), with the paths of its ROMs. |
//! | `close` | Stops the sound and frees the machine. |
//! | `kinds` | The kinds that this build has. |
//! | `load BYTES` | Loads a game file (.nes) and powers on. |
//! | `reset ?hard?` | Resets the machine. |
//! | `pad PORT BITS` | Sets the buttons of a pad: an int, or a list of names `a b select start up down left right`. |
//! | `run N` | Runs N frames with the pads; their sound goes to the output when it is on. Gives the frame count. |
//! | `show PHOTO ?SCALE?` | Puts the last picture in a photo image, each pixel SCALE by SCALE. |
//! | `sound on\|off` | Starts or stops the output. `on` gives 0 when the system has no device. |
//! | `peek ADDR` | A byte of the work RAM. |
//! | `info` | A dict: `kind`, `width`, `height`, `fps`, `rate`, `frames`, `sound`, `fill`, `target`, `checksum`, `samples`, `peak`. |
//!
//! The tab paces the frames: it runs a frame when the clock says one is
//! due, and one more or one less when `fill` of the sound drifts from
//! `target` (src/game/tab.tcl).
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const ztcl = @import("ztcl");
const ztk = @import("ztk");
const machine = @import("machine.zig");
const fake = @import("fake.zig");
const audio = @import("audio.zig");
const nes = @import("../target/nes/machine.zig");
const c64 = @import("../target/c64/machine.zig");

const Interp = ztcl.Interp;
const Value = ztcl.Value;
const Error = ztcl.Error;
const Cmd = ztcl.interp.Cmd;

const State = struct {
    m: ?machine.Machine = null,
    kind: []const u8 = "",
    pads: [2]machine.Pad = .{ .{}, .{} },
    frames: u64 = 0,
    out: audio.Output = .{},
    scaled: std.ArrayList(u8) = .empty,
};

var state: State = .{};
var gpa_: std.mem.Allocator = undefined;

pub fn register(it: *Interp, gpa: std.mem.Allocator) !void {
    gpa_ = gpa;
    try it.register("gamekit::machine", cmdMachine);
}

/// Closes the machine and frees the picture buffer, at the end of the
/// program.
pub fn deinit() void {
    close();
    state.scaled.deinit(gpa_);
    state.scaled = .empty;
}

fn eq(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn close() void {
    state.out.stop();
    if (state.m) |m| m.deinit();
    state.m = null;
    state.kind = "";
    state.frames = 0;
    state.pads = .{ .{}, .{} };
}

fn need(it: *Interp) Error!machine.Machine {
    return state.m orelse it.fail("no machine: use gamekit::machine open", .{});
}

fn bytesOf(it: *Interp, v: Value) Error![]const u8 {
    if (v == .bytes) return v.bytes.data;
    const s = try it.str(v);
    const out = try it.alloc().alloc(u8, s.len);
    var n: usize = 0;
    var view = std.unicode.Utf8View.init(s) catch return it.fail("bad bytes", .{});
    var iter = view.iterator();
    while (iter.nextCodepoint()) |c| {
        if (c > 0xff) return it.fail("character U+{X:0>4} is not a byte", .{c});
        out[n] = @intCast(c);
        n += 1;
    }
    return out[0..n];
}

fn padOf(it: *Interp, v: Value) Error!machine.Pad {
    const s = try it.str(v);
    if (std.fmt.parseInt(u8, s, 0)) |n| return @bitCast(n) else |_| {}
    var bits: u8 = 0;
    for (try it.list(v)) |item| {
        const name = try it.str(item);
        bits |= machine.Pad.bit(name) orelse return it.fail("bad button \"{s}\": must be a, b, select, start, up, down, left, or right", .{name});
    }
    return @bitCast(bits);
}

fn cmdMachine(it: *Interp, argv: []const Value, _: ?*Cmd) Error!Value {
    if (argv.len < 2) return it.fail("wrong # args: should be \"gamekit::machine subcommand ?arg ...?\"", .{});
    const sub = try it.str(argv[1]);
    const args = argv[2..];
    if (eq(sub, "kinds")) {
        var vals: [3]Value = undefined;
        var n: usize = 0;
        vals[n] = .{ .str = "fake" };
        n += 1;
        if (nes.available) {
            vals[n] = .{ .str = "nes" };
            n += 1;
        }
        if (c64.available) {
            vals[n] = .{ .str = "c64" };
            n += 1;
        }
        return ztcl.value.newList(it.alloc(), try it.alloc().dupe(Value, vals[0..n]));
    }
    if (eq(sub, "open")) {
        if (args.len != 1 and args.len != 4) return it.fail("wrong # args: should be \"gamekit::machine open KIND ?KERNAL BASIC CHARGEN?\"", .{});
        const kind = try it.str(args[0]);
        if (!eq(kind, "fake") and !eq(kind, "nes") and !eq(kind, "c64")) {
            return it.fail("bad machine \"{s}\": must be fake, nes, or c64", .{kind});
        }
        if (eq(kind, "c64") and args.len != 4) return it.fail("the c64 machine needs its ROMs: gamekit::machine open c64 KERNAL BASIC CHARGEN", .{});
        close();
        if (eq(kind, "fake")) {
            const f = fake.Fake.create(gpa_) catch return it.fail("out of memory", .{});
            state.m = f.machine_();
            state.kind = "fake";
        } else if (eq(kind, "nes")) {
            const n = nes.Nes.create(gpa_) catch return it.fail("this build of gamekit has no NES machine", .{});
            state.m = n.machine_();
            state.kind = "nes";
        } else if (eq(kind, "c64")) {
            if (args.len != 4) return it.fail("the c64 machine needs its ROMs: gamekit::machine open c64 KERNAL BASIC CHARGEN", .{});
            const roms: c64.Roms = .{
                .kernal = try it.alloc().dupeSentinel(u8, try it.str(args[1]), 0),
                .basic = try it.alloc().dupeSentinel(u8, try it.str(args[2]), 0),
                .chargen = try it.alloc().dupeSentinel(u8, try it.str(args[3]), 0),
            };
            const m = c64.C64.create(gpa_, roms, 48000) catch |e| switch (e) {
                error.BadRoms => return it.fail("the ROMs of the C64 must be 8192, 8192, and 4096 bytes", .{}),
                error.OutOfMemory => return it.fail("out of memory", .{}),
                error.NoMachine => return it.fail("this build of gamekit has no C64 machine", .{}),
            };
            state.m = m.machine_();
            state.kind = "c64";
        } else {
            return it.fail("bad machine \"{s}\": must be fake, nes, or c64", .{kind});
        }
        return .{ .str = "" };
    }
    if (eq(sub, "close")) {
        close();
        return .{ .str = "" };
    }
    if (eq(sub, "load")) {
        if (args.len != 1) return it.fail("wrong # args: should be \"gamekit::machine load BYTES\"", .{});
        const m = try need(it);
        const bytes = try bytesOf(it, args[0]);
        m.load(bytes) catch return it.fail("the {s} machine cannot load this file ({d} bytes)", .{ state.kind, bytes.len });
        state.frames = 0;
        // The device thread moves the tail of the ring, so the device stops while the window clears it.
        const was_on = state.out.on;
        state.out.stop();
        state.out.ring.clear();
        if (was_on) _ = state.out.start(m.rate());
        return .{ .str = "" };
    }
    if (eq(sub, "reset")) {
        const m = try need(it);
        const hard = args.len > 0 and eq(try it.str(args[0]), "hard");
        m.reset(hard);
        return .{ .str = "" };
    }
    if (eq(sub, "pad")) {
        if (args.len != 2) return it.fail("wrong # args: should be \"gamekit::machine pad PORT BITS\"", .{});
        const port = try it.int(args[0]);
        if (port < 1 or port > 2) return it.fail("bad port {d}: must be 1 or 2", .{port});
        state.pads[@intCast(port - 1)] = try padOf(it, args[1]);
        return .{ .str = "" };
    }
    if (eq(sub, "run")) {
        if (args.len != 1) return it.fail("wrong # args: should be \"gamekit::machine run N\"", .{});
        const m = try need(it);
        const n = try it.int(args[0]);
        if (n < 0 or n > 600) return it.fail("bad frame count {d}: must be 0 to 600", .{n});
        var i: i64 = 0;
        while (i < n) : (i += 1) {
            m.frame(state.pads);
            state.frames += 1;
            if (state.out.on) _ = state.out.ring.push(m.samples());
        }
        return .{ .int = @intCast(state.frames) };
    }
    if (eq(sub, "show")) {
        if (args.len < 1 or args.len > 2) return it.fail("wrong # args: should be \"gamekit::machine show PHOTO ?SCALE?\"", .{});
        const m = try need(it);
        const name = try it.str(args[0]);
        // The scale may have a fraction, so the picture fits the tab of a
        // small screen: each pixel of the output takes the nearest pixel.
        const scale: f64 = if (args.len == 2) std.math.clamp(try it.real(args[1]), 1, 6) else 1;
        const app = ztk.App.of(it);
        const photo = app.images.find(name) orelse return it.fail("no photo image \"{s}\"", .{name});
        const pic = m.picture();
        if (pic.width == 0) return .{ .str = "" };
        const w: u32 = @intFromFloat(@floor(@as(f64, @floatFromInt(pic.width)) * scale));
        const h: u32 = @intFromFloat(@floor(@as(f64, @floatFromInt(pic.height)) * scale));
        state.scaled.resize(gpa_, w * h * 4) catch return it.fail("out of memory", .{});
        machine.scaleRgbaTo(pic, w, h, state.scaled.items);
        const block: ztk.image.Block = .{
            .pixels = state.scaled.items.ptr,
            .width = @intCast(w),
            .height = @intCast(h),
            .pitch = @intCast(w * 4),
            .pixel_size = 4,
            .offset = .{ 0, 1, 2, 3 },
        };
        ztk.image.putBlock(app, photo, block, 0, 0, @intCast(w), @intCast(h), false) catch return it.fail("out of memory", .{});
        return .{ .str = "" };
    }
    if (eq(sub, "sound")) {
        if (args.len != 1) return it.fail("wrong # args: should be \"gamekit::machine sound on|off\"", .{});
        const m = try need(it);
        const s = try it.str(args[0]);
        if (eq(s, "on")) return .{ .int = @intFromBool(state.out.start(m.rate())) };
        state.out.stop();
        return .{ .int = 0 };
    }
    if (eq(sub, "peek")) {
        if (args.len != 1) return it.fail("wrong # args: should be \"gamekit::machine peek ADDR\"", .{});
        const m = try need(it);
        const addr = try it.int(args[0]);
        if (addr < 0 or addr > 0xffff) return it.fail("bad address {d}", .{addr});
        return .{ .int = m.peek(@intCast(addr)) };
    }
    if (eq(sub, "info")) {
        const m = try need(it);
        const pic = m.picture();
        const smp = m.samples();
        var peak: i32 = 0;
        for (smp) |s| peak = @max(peak, @as(i32, @intCast(@abs(@as(i32, s)))));
        const text = try std.fmt.allocPrint(it.alloc(), "kind {s} width {d} height {d} fps {d:.4} rate {d} frames {d} sound {d} fill {d} target {d} checksum {d} samples {d} peak {d}", .{
            state.kind,          pic.width,              pic.height,                    m.fps(),
            m.rate(),            state.frames,           @intFromBool(state.out.on),    state.out.ring.fill(),
            state.out.target(),  machine.checksum(pic),  smp.len,                       peak,
        });
        return .{ .str = text };
    }
    return it.fail("bad subcommand \"{s}\": must be close, info, kinds, load, open, pad, peek, reset, run, show, or sound", .{sub});
}
