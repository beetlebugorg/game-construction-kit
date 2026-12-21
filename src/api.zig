//! The Tcl commands of the Zig models, under `gamekit::`.
//!
//! | Command | Result |
//! |---|---|
//! | `gamekit::sprite check FORMAT ROWS` | A list of faults `{row col text}`, empty when the frame is good. |
//! | `gamekit::sprite encode FORMAT ROWS` | The bytes of the frame (`sprite/codec.zig`). |
//! | `gamekit::sprite decode FORMAT BYTES ?WIDTH?` | The rows of the bytes. |
//! | `gamekit::palette c64\|nes` | The colors of the target as `#rrggbb`: 16 or 64. |
//! | `gamekit::palette names` | The names of the 16 colors of the C64. |
//! | `gamekit::sound check DICT` | An error when the dict is no sound (`sound/sound.zig`). |
//! | `gamekit::sound render DICT ?RATE?` | The bytes of a WAV file. |
//! | `gamekit::sound plot DICT KIND N` | N numbers: `cycle`, `envelope`, `pitch`, `filter`, or `output` (the peak of each of N slices). |
//! | `gamekit::sound duration DICT` | The length in milliseconds. |
//! | `gamekit::sound levels PCM CHANNELS RATE FPS` | The mean of the absolute value of the 16-bit samples of PCM, FPS times a second, for the lip sync (`avatar/lipsync.tcl`). |
//! | `gamekit::sound mix GAIN EVENTS ?RATE?` | The bytes of a WAV file of a tune: EVENTS is a list of `{AT_MS LEN_MS DICT}`, each a sound at a time, cut after LEN_MS (`sound.mix`). |
//! | `gamekit::nes stubrom CHR` | The bytes of a .nes file with CHR as its CHR ROM (`target/nes/ines.zig`). |
//! | `gamekit::nes preview CHR NAMES PALETTE SPRITE X Y ?ATTRS?` | The bytes of the preview ROM (`target/nes/preview.zig`): NAMES is 960 tile numbers, PALETTE 32 colors, SPRITE 4 tile numbers, ATTRS the 64 bytes of the attribute table (all palette 0 when left out). |
//!
//! | `gamekit::gif DELAY PNGS` | The bytes of a looping GIF of the PNG images of the list PNGS, each shown DELAY hundredths of a second (`ui/gif.zig`). |
//!
//! ROWS is a Tcl list of row strings. A BYTES argument is a byte array,
//! or a string with one character from U+0000 to U+00FF for each byte.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const ztcl = @import("ztcl");
const codec = @import("sprite/codec.zig");
const palette = @import("sprite/palette.zig");
const sound = @import("sound/sound.zig");
const ines = @import("target/nes/ines.zig");
const preview = @import("target/nes/preview.zig");
const gif = @import("ui/gif.zig");
const ztk = @import("ztk");

const Interp = ztcl.Interp;
const Value = ztcl.Value;
const Error = ztcl.Error;
const Cmd = ztcl.interp.Cmd;

pub fn register(it: *Interp) !void {
    try it.register("gamekit::sprite", cmdSprite);
    try it.register("gamekit::palette", cmdPalette);
    try it.register("gamekit::sound", cmdSound);
    try it.register("gamekit::nes", cmdNes);
    try it.register("gamekit::gif", cmdGif);
}

fn cmdGif(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len != 3) return it.fail("wrong # args: should be \"gamekit::gif DELAY PNGS\"", .{});
    const delay = try it.int(args[1]);
    if (delay < 1 or delay > 6000) return it.fail("bad delay {d}: must be 1 to 6000", .{delay});
    const items = try it.list(args[2]);
    const frames = try it.alloc().alloc(gif.Frame, items.len);
    for (items, 0..) |item, i| {
        const img = ztk.png.decode(it.alloc(), try bytesOf(it, item)) catch |e| {
            if (e == error.OutOfMemory) return error.OutOfMemory;
            return it.fail("frame {d} is no PNG image", .{i});
        };
        frames[i] = .{ .width = img.width, .height = img.height, .rgba = img.pixels };
    }
    const out = gif.encode(it.alloc(), frames, @intCast(delay)) catch |e| switch (e) {
        error.NoFrames => return it.fail("no frames", .{}),
        error.SizeDiffers => return it.fail("the frames differ in size", .{}),
        error.TooLarge => return it.fail("the image is too large for a GIF", .{}),
        else => return error.OutOfMemory,
    };
    return ztcl.value.newBytes(it.alloc(), out);
}

fn eq(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

/// The bytes of an argument.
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

fn rowsOf(it: *Interp, v: Value) Error!codec.Frame {
    const items = try it.list(v);
    const rows = try it.alloc().alloc([]const u8, items.len);
    var width: usize = 0;
    for (items, 0..) |item, i| {
        rows[i] = try it.str(item);
        width = @max(width, rows[i].len);
    }
    return .{ .width = width, .rows = rows };
}

fn formatOf(it: *Interp, v: Value) Error!codec.Format {
    const s = try it.str(v);
    return codec.Format.parse(s) orelse return it.fail("bad format \"{s}\": must be c64char, c64hires, c64multi, or nes", .{s});
}

fn strList(it: *Interp, items: []const []const u8) Error!Value {
    const vals = try it.alloc().alloc(Value, items.len);
    for (items, 0..) |s, i| vals[i] = .{ .str = s };
    return ztcl.value.newList(it.alloc(), vals);
}

/// The largest width that `gamekit::sprite decode` takes, in pixels.
const max_width = 1024;

/// The width argument of `gamekit::sprite decode`, checked before the cast.
fn widthOf(it: *Interp, v: Value) Error!usize {
    const w = try it.int(v);
    if (w < 1 or w > max_width) return it.fail("the width must be from 1 to {d}", .{max_width});
    return @intCast(w);
}

fn cmdSprite(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len < 2) return it.fail("wrong # args: should be \"gamekit::sprite check|encode|decode ...\"", .{});
    const sub = try it.str(args[1]);
    if (eq(sub, "check") or eq(sub, "encode")) {
        if (args.len != 4) return it.fail("wrong # args: should be \"gamekit::sprite {s} format rows\"", .{sub});
        const f = try formatOf(it, args[2]);
        const frame = try rowsOf(it, args[3]);
        if (eq(sub, "check")) {
            var faults: [64]codec.Fault = undefined;
            const n = @min(codec.check(f, frame, &faults), faults.len);
            const vals = try it.alloc().alloc(Value, n);
            for (faults[0..n], 0..) |ft, i| {
                const parts = try it.alloc().alloc(Value, 3);
                parts[0] = .{ .int = @intCast(ft.row) };
                parts[1] = .{ .int = @intCast(ft.col) };
                parts[2] = .{ .str = ft.text };
                vals[i] = try ztcl.value.newList(it.alloc(), parts);
            }
            return ztcl.value.newList(it.alloc(), vals);
        }
        const out = try it.alloc().alloc(u8, codec.size(f, frame));
        codec.encode(f, frame, out);
        return ztcl.value.newBytes(it.alloc(), out);
    }
    if (eq(sub, "decode")) {
        if (args.len < 4 or args.len > 5) return it.fail("wrong # args: should be \"gamekit::sprite decode format bytes ?width?\"", .{});
        const f = try formatOf(it, args[2]);
        const bytes = try bytesOf(it, args[3]);
        const width: usize = if (args.len == 5) try widthOf(it, args[4]) else if (f == .c64hires) 24 else if (f == .c64multi) 12 else if (f == .c64char) 4 else 8;
        if (f == .nes and width < 8) return it.fail("the nes width must be at least 8", .{});
        const need: usize = switch (f) {
            .c64hires, .c64multi => 63,
            .c64char => 8,
            .nes => 16 * (width / 8),
        };
        if (width == 0 or width % 8 != 0 and f == .nes) return it.fail("the width must be a multiple of 8", .{});
        if (bytes.len < need or (f == .nes and bytes.len % need != 0)) return it.fail("wrong byte count {d}", .{bytes.len});
        const h: usize = if (f == .nes) bytes.len / 16 / (width / 8) * 8 else if (f == .c64char) 8 else 21;
        const min_w: usize = if (f == .c64char) 4 else 0;
        // The c64 rows have a fixed width in codec.decode, whatever the width argument.
        const row_w: usize = switch (f) {
            .c64hires => 24,
            .c64multi => 12,
            else => @max(width, min_w),
        };
        const buf = try it.alloc().alloc(u8, h * row_w);
        const rows = try it.alloc().alloc([]const u8, h);
        _ = codec.decode(f, bytes, width, buf, rows);
        return strList(it, rows);
    }
    return it.fail("bad subcommand \"{s}\": must be check, decode, or encode", .{sub});
}

fn cmdPalette(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len != 2) return it.fail("wrong # args: should be \"gamekit::palette c64|nes|names\"", .{});
    const which = try it.str(args[1]);
    if (eq(which, "names")) return strList(it, &palette.c64_names);
    const n: usize = if (eq(which, "c64")) 16 else if (eq(which, "nes")) 64 else return it.fail("bad palette \"{s}\": must be c64, names, or nes", .{which});
    const items = try it.alloc().alloc([]const u8, n);
    for (0..n) |i| {
        const rgb = if (n == 16) palette.c64[i] else palette.nes(@intCast(i));
        const buf = try it.alloc().create([7]u8);
        items[i] = palette.hex(rgb, buf);
    }
    return strList(it, items);
}

fn soundOf(it: *Interp, v: Value) Error!sound.Sound {
    const items = try it.list(v);
    const pairs = try it.alloc().alloc([]const u8, items.len);
    for (items, 0..) |item, i| pairs[i] = try it.str(item);
    return sound.parse(pairs) catch return it.fail("{s}", .{sound.parse_error[0..sound.parse_error_len]});
}

fn cmdSound(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len < 3) return it.fail("wrong # args: should be \"gamekit::sound check|duration|plot|render dict ...\"", .{});
    const sub = try it.str(args[1]);
    if (eq(sub, "mix")) return mixTune(it, args);
    if (eq(sub, "levels")) return levels(it, args);
    const s = try soundOf(it, args[2]);
    if (eq(sub, "check")) return .{ .str = "" };
    if (eq(sub, "duration")) return .{ .double = s.durationMs() };
    if (eq(sub, "render")) {
        const rate: u32 = if (args.len > 3) @intCast(std.math.clamp(try it.int(args[3]), 8000, 96000)) else 44100;
        const n: usize = @intFromFloat(s.durationMs() * @as(f64, @floatFromInt(rate)) / 1000);
        const samples = try it.alloc().alloc(f32, n);
        defer it.alloc().free(samples);
        s.render(@floatFromInt(rate), samples);
        const bytes = sound.wav.encode(it.alloc(), samples, rate) catch return error.OutOfMemory;
        return ztcl.value.newBytes(it.alloc(), bytes);
    }
    if (eq(sub, "plot")) {
        if (args.len != 5) return it.fail("wrong # args: should be \"gamekit::sound plot dict kind n\"", .{});
        const kind = try it.str(args[3]);
        const n: usize = @intCast(std.math.clamp(try it.int(args[4]), 2, 4096));
        const pts = try it.alloc().alloc(f64, n);
        if (eq(kind, "cycle")) {
            s.cycle(pts);
        } else if (eq(kind, "envelope")) {
            s.envelope(pts);
        } else if (eq(kind, "pitch")) {
            s.pitch(pts);
        } else if (eq(kind, "filter")) {
            s.filterResponse(pts);
        } else if (eq(kind, "output")) {
            const rate = 22050.0;
            const total: usize = @max(@as(usize, @intFromFloat(s.durationMs() * rate / 1000)), n);
            const samples = try it.alloc().alloc(f32, total);
            defer it.alloc().free(samples);
            s.render(rate, samples);
            for (pts, 0..) |*p, k| {
                const a = k * total / n;
                const b = (k + 1) * total / n;
                var peak: f32 = 0;
                for (samples[a..b]) |x| peak = @max(peak, @abs(x));
                p.* = peak;
            }
        } else return it.fail("bad kind \"{s}\": must be cycle, envelope, filter, output, or pitch", .{kind});
        const vals = try it.alloc().alloc(Value, n);
        for (pts, 0..) |p, k| vals[k] = .{ .double = @round(p * 10000) / 10000 };
        return ztcl.value.newList(it.alloc(), vals);
    }
    return it.fail("bad subcommand \"{s}\": must be check, duration, plot, or render", .{sub});
}

fn levels(it: *Interp, args: []const Value) Error!Value {
    if (args.len != 6) return it.fail("wrong # args: should be \"gamekit::sound levels pcm channels rate fps\"", .{});
    const pcm = try bytesOf(it, args[2]);
    const ch: usize = @intCast(std.math.clamp(try it.int(args[3]), 1, 8));
    const rate: usize = @intCast(std.math.clamp(try it.int(args[4]), 1000, 192000));
    const fps: usize = @intCast(std.math.clamp(try it.int(args[5]), 1, 1000));
    const n = pcm.len / 2;
    const step = @max(1, rate / fps) * ch;
    const count = (n + step - 1) / step;
    const vals = try it.alloc().alloc(Value, count);
    for (vals, 0..) |*v, k| {
        const a = k * step;
        const b = @min(a + step, n);
        var sum: f64 = 0;
        for (a..b) |i| sum += @abs(@as(f64, @floatFromInt(std.mem.readInt(i16, pcm[i * 2 ..][0..2], .little))));
        v.* = .{ .double = sum / @as(f64, @floatFromInt(step)) };
    }
    return ztcl.value.newList(it.alloc(), vals);
}

fn mixTune(it: *Interp, args: []const Value) Error!Value {
    if (args.len < 4 or args.len > 5) return it.fail("wrong # args: should be \"gamekit::sound mix gain events ?rate?\"", .{});
    const gain: f32 = @floatCast(std.math.clamp(try it.real(args[2]), 0, 1));
    const rate: u32 = if (args.len > 4) @intCast(std.math.clamp(try it.int(args[4]), 8000, 96000)) else 44100;
    const items = try it.list(args[3]);
    if (items.len > 4096) return it.fail("a tune has at most 4096 notes", .{});
    const events = try it.alloc().alloc(sound.Event, items.len);
    for (items, 0..) |item, i| {
        const e = try it.list(item);
        if (e.len != 3) return it.fail("bad event: must be {{AT_MS LEN_MS DICT}}", .{});
        events[i] = .{ .at_ms = std.math.clamp(try it.real(e[0]), 0, 300_000), .len_ms = std.math.clamp(try it.real(e[1]), 0, 10_000), .sound = try soundOf(it, e[2]) };
    }
    const samples = sound.mix(it.alloc(), events, gain, @floatFromInt(rate)) catch return error.OutOfMemory;
    defer it.alloc().free(samples);
    const bytes = sound.wav.encode(it.alloc(), samples, rate) catch return error.OutOfMemory;
    return ztcl.value.newBytes(it.alloc(), bytes);
}

fn cmdNes(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len == 3 and eq(try it.str(args[1]), "stubrom")) {
        const chr = try bytesOf(it, args[2]);
        const rom = ines.stubRom(it.alloc(), chr) catch return error.OutOfMemory;
        return ztcl.value.newBytes(it.alloc(), rom);
    }
    if ((args.len == 8 or args.len == 9) and eq(try it.str(args[1]), "preview")) {
        const chr = try bytesOf(it, args[2]);
        var screen: preview.Screen = .{};
        try bytesInto(it, args[3], &screen.names, "NAMES");
        try bytesInto(it, args[4], &screen.palette, "PALETTE");
        try bytesInto(it, args[5], &screen.sprite, "SPRITE");
        screen.x = try byteOf(it, args[6]);
        screen.y = try byteOf(it, args[7]);
        if (args.len == 9) try bytesInto(it, args[8], &screen.attrs, "ATTRS");
        const rom = preview.rom(it.alloc(), chr, screen) catch return error.OutOfMemory;
        return ztcl.value.newBytes(it.alloc(), rom);
    }
    return it.fail("wrong # args: should be \"gamekit::nes stubrom CHR\" or \"gamekit::nes preview CHR NAMES PALETTE SPRITE X Y ?ATTRS?\"", .{});
}

fn byteOf(it: *Interp, v: Value) Error!u8 {
    const n = try it.int(v);
    if (n < 0 or n > 255) return it.fail("bad byte {d}: must be 0 to 255", .{n});
    return @intCast(n);
}

/// A Tcl list of ints into `out`; the list may be shorter, not longer.
fn bytesInto(it: *Interp, v: Value, out: []u8, what: []const u8) Error!void {
    const items = try it.list(v);
    if (items.len > out.len) return it.fail("{s} has {d} items: at most {d}", .{ what, items.len, out.len });
    for (items, 0..) |item, i| out[i] = try byteOf(it, item);
}

test {
    _ = codec;
    _ = palette;
    _ = sound;
    _ = ines;
    _ = preview;
    _ = gif;
}
