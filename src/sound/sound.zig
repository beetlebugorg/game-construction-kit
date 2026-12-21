//! The sound model: the parameters of a sound file, and the data of the
//! plots of the sound editor.
//!
//! A sound file (`sounds/NAME.sound`) is a Tcl dict. The key `chip` is
//! `sid` or `apu`, and the other keys are the fields of `sid.Params` or
//! `apu.Params` with the same names. `parse` reads the pairs of the
//! dict, gives an error for an unknown key or a bad value, and keeps
//! the defaults of the other fields. The keys `name`, `description`,
//! and `notes` are text for people and the agent, and the model skips
//! them.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
pub const sid = @import("sid.zig");
pub const apu = @import("apu.zig");
pub const wav = @import("wav.zig");

pub const Sound = union(enum) {
    sid: sid.Params,
    apu: apu.Params,

    pub fn durationMs(s: Sound) f64 {
        return switch (s) {
            .sid => |p| sid.durationMs(p),
            .apu => |p| apu.durationMs(p),
        };
    }

    pub fn render(s: Sound, rate: f64, out: []f32) void {
        switch (s) {
            .sid => |p| sid.render(p, rate, out),
            .apu => |p| apu.render(p, rate, out),
        }
    }

    pub fn envelope(s: Sound, out: []f64) void {
        switch (s) {
            .sid => |p| sid.envelope(p, out),
            .apu => |p| apu.envelope(p, out),
        }
    }

    pub fn cycle(s: Sound, out: []f64) void {
        switch (s) {
            .sid => |p| sid.cycle(p, out),
            .apu => |p| apu.cycle(p, out),
        }
    }

    pub fn pitch(s: Sound, out: []f64) void {
        switch (s) {
            .sid => |p| {
                const total = sid.durationMs(p);
                for (out, 0..) |*v, n| v.* = sid.freqAt(p, total * @as(f64, @floatFromInt(n)) / @as(f64, @floatFromInt(out.len)));
            },
            .apu => |p| apu.pitch(p, out),
        }
    }

    /// The gain of the filter in dB at `out.len` frequencies from 20 Hz
    /// to 20 kHz on a log scale. A sound with no filter has 0 dB.
    pub fn filterResponse(s: Sound, out: []f64) void {
        const p = switch (s) {
            .sid => |q| q,
            .apu => {
                @memset(out, 0);
                return;
            },
        };
        const fc = sid.cutoffHz(p.cutoff);
        const damp = 1.4 - @as(f64, @floatFromInt(p.resonance)) * 0.08;
        for (out, 0..) |*v, n| {
            const k = @as(f64, @floatFromInt(n)) / @as(f64, @floatFromInt(@max(out.len - 1, 1)));
            const f = 20 * std.math.pow(f64, 1000, k);
            const x = f / fc;
            const den = @sqrt((1 - x * x) * (1 - x * x) + (damp * x) * (damp * x));
            const g = switch (p.filter) {
                .none => 1,
                .low => 1 / den,
                .band => damp * x / den,
                .high => x * x / den,
            };
            v.* = 20 * @log10(@max(g, 1e-6));
        }
    }
};

/// One note of a tune: a sound that starts at `at_ms` and stops at the
/// latest after `len_ms`, when the next note of its voice starts.
pub const Event = struct { at_ms: f64, len_ms: f64, sound: Sound };

/// The samples of a tune: the sum of each event times `gain`. A tune is
/// at most 5 minutes long.
pub fn mix(a: std.mem.Allocator, events: []const Event, gain: f32, rate: f64) ![]f32 {
    var end_ms: f64 = 0;
    for (events) |e| end_ms = @max(end_ms, e.at_ms + @min(e.len_ms, e.sound.durationMs()));
    const total: usize = @intFromFloat(@min(end_ms, 300_000) * rate / 1000);
    const out = try a.alloc(f32, total);
    @memset(out, 0);
    for (events) |e| {
        const start: usize = @intFromFloat(@max(e.at_ms, 0) * rate / 1000);
        if (start >= total) continue;
        const n: usize = @min(@as(usize, @intFromFloat(@min(e.len_ms, e.sound.durationMs()) * rate / 1000)), total - start);
        const buf = try a.alloc(f32, n);
        defer a.free(buf);
        e.sound.render(rate, buf);
        for (buf, out[start..][0..n]) |x, *o| o.* += x * gain;
    }
    return out;
}

test "mix" {
    const s = try parse(&.{ "chip", "sid", "gate_ms", "50", "attack", "0", "sustain", "15" });
    const out = try mix(std.testing.allocator, &.{ .{ .at_ms = 0, .len_ms = 100, .sound = s }, .{ .at_ms = 100, .len_ms = 20, .sound = s } }, 0.5, 1000);
    defer std.testing.allocator.free(out);
    try std.testing.expectEqual(@as(usize, 120), out.len);
    var peak: f32 = 0;
    for (out) |x| peak = @max(peak, @abs(x));
    try std.testing.expect(peak > 0 and peak <= 0.5001);
}

pub const ParseError = error{ UnknownKey, BadValue, BadChip, OddList, DuplicateKey };

/// The range of a number field: the values of the editor (`sound.tcl`
/// lists the same ranges for the boxes).
const Range = struct { key: []const u8, lo: i32, hi: i32 };

const sid_ranges = [_]Range{
    .{ .key = "freq", .lo = 1, .hi = 3995 },
    .{ .key = "freq_end", .lo = 0, .hi = 3995 },
    .{ .key = "sweep_ms", .lo = 0, .hi = 10000 },
    .{ .key = "pw", .lo = 0, .hi = 4095 },
    .{ .key = "pw_end", .lo = -1, .hi = 4095 },
    .{ .key = "gate_ms", .lo = 0, .hi = 10000 },
    .{ .key = "cutoff", .lo = 0, .hi = 2047 },
    .{ .key = "vibrato_hz", .lo = 0, .hi = 50 },
    .{ .key = "vibrato_cents", .lo = 0, .hi = 1200 },
};

const apu_ranges = [_]Range{
    .{ .key = "freq", .lo = 1, .hi = 12000 },
    .{ .key = "length_ms", .lo = 0, .hi = 10000 },
    .{ .key = "duration_ms", .lo = 1, .hi = 10000 },
};

fn rangeOf(ranges: []const Range, key: []const u8) ?Range {
    for (ranges) |r| if (std.mem.eql(u8, r.key, key)) return r;
    return null;
}

/// The text of the last error of `parse`.
pub var parse_error: [128]u8 = undefined;
pub var parse_error_len: usize = 0;

fn setError(comptime fmt: []const u8, args: anytype) void {
    const s = std.fmt.bufPrint(&parse_error, fmt, args) catch parse_error[0..0];
    parse_error_len = s.len;
}

fn setField(comptime T: type, p: *T, key: []const u8, val: []const u8, ranges: []const Range) ParseError!void {
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, info.field_types) |fname, F| {
        if (std.mem.eql(u8, fname, key)) {
            switch (@typeInfo(F)) {
                .float => {
                    const x = std.fmt.parseFloat(f64, val) catch {
                        setError("bad number \"{s}\" for {s}", .{ val, key });
                        return error.BadValue;
                    };
                    // A value out of this range is no sound, and NaN would
                    // reach a conversion to an integer.
                    if (!std.math.isFinite(x) or x < -1 or x > 100_000) {
                        setError("{s} is out of range: \"{s}\"", .{ key, val });
                        return error.BadValue;
                    }
                    if (rangeOf(ranges, key)) |r| if (x < @as(f64, @floatFromInt(r.lo)) or x > @as(f64, @floatFromInt(r.hi))) {
                        setError("{s} must be {d} to {d}: \"{s}\"", .{ key, r.lo, r.hi, val });
                        return error.BadValue;
                    };
                    @field(p, fname) = x;
                },
                .int => @field(p, fname) = std.fmt.parseInt(F, val, 0) catch {
                    setError("{s} must be 0 to {d}: \"{s}\"", .{ key, std.math.maxInt(F), val });
                    return error.BadValue;
                },
                .bool => @field(p, fname) = if (std.mem.eql(u8, val, "1") or std.mem.eql(u8, val, "true") or std.mem.eql(u8, val, "yes"))
                    true
                else if (std.mem.eql(u8, val, "0") or std.mem.eql(u8, val, "false") or std.mem.eql(u8, val, "no"))
                    false
                else {
                    setError("{s} must be 0 or 1: \"{s}\"", .{ key, val });
                    return error.BadValue;
                },
                .@"enum" => @field(p, fname) = std.meta.stringToEnum(F, val) orelse {
                    setError("bad value \"{s}\" for {s}", .{ val, key });
                    return error.BadValue;
                },
                else => @compileError("no parse for " ++ fname),
            }
            return;
        }
    }
    setError("unknown key \"{s}\"", .{key});
    return error.UnknownKey;
}

const text_keys = [_][]const u8{ "name", "description", "notes", "chip" };

/// The sound of the key and value pairs of a sound file.
pub fn parse(pairs: []const []const u8) ParseError!Sound {
    if (pairs.len % 2 != 0) {
        setError("the dict has an odd count of words", .{});
        return error.OddList;
    }
    var chip: []const u8 = "sid";
    var i: usize = 0;
    while (i < pairs.len) : (i += 2) if (std.mem.eql(u8, pairs[i], "chip")) {
        chip = pairs[i + 1];
    };
    var s: Sound = if (std.mem.eql(u8, chip, "sid")) .{ .sid = .{} } else if (std.mem.eql(u8, chip, "apu")) .{ .apu = .{} } else {
        setError("chip must be sid or apu: \"{s}\"", .{chip});
        return error.BadChip;
    };
    // A key set twice gives the last value silently, so the file is refused.
    i = 0;
    while (i < pairs.len) : (i += 2) {
        var j: usize = 0;
        while (j < i) : (j += 2) if (std.mem.eql(u8, pairs[j], pairs[i])) {
            setError("{s} is set twice", .{pairs[i]});
            return error.DuplicateKey;
        };
    }
    i = 0;
    outer: while (i < pairs.len) : (i += 2) {
        for (text_keys) |k| if (std.mem.eql(u8, pairs[i], k)) continue :outer;
        switch (s) {
            .sid => |*p| try setField(sid.Params, p, pairs[i], pairs[i + 1], &sid_ranges),
            .apu => |*p| try setField(apu.Params, p, pairs[i], pairs[i + 1], &apu_ranges),
        }
    }
    return s;
}

test "parse sid" {
    const s = try parse(&.{ "chip", "sid", "wave", "noise", "attack", "3", "cutoff", "900", "name", "boom" });
    try std.testing.expectEqual(sid.Wave.noise, s.sid.wave);
    try std.testing.expectEqual(@as(u4, 3), s.sid.attack);
}

test "parse errors" {
    try std.testing.expectError(error.UnknownKey, parse(&.{ "chip", "sid", "colour", "1" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "attack", "16" }));
    try std.testing.expectError(error.BadChip, parse(&.{ "chip", "ay" }));
}

test "parse rejects nan and huge numbers" {
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "freq", "nan" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "gate_ms", "1e300" }));
}

test "parse rejects values outside the editor ranges" {
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "freq", "-1" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "freq", "0" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "pw", "-1" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "cutoff", "100000" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "sid", "gate_ms", "100000" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "apu", "freq", "0" }));
    try std.testing.expectError(error.BadValue, parse(&.{ "chip", "apu", "duration_ms", "0" }));
    _ = try parse(&.{ "chip", "sid", "pw_end", "-1", "freq_end", "0" });
}

test "parse rejects a key that is set twice" {
    try std.testing.expectError(error.DuplicateKey, parse(&.{ "chip", "sid", "attack", "3", "attack", "9" }));
}

test "parse apu" {
    const s = try parse(&.{ "chip", "apu", "channel", "noise", "noise_short", "1" });
    try std.testing.expect(s.apu.noise_short);
}

test {
    _ = sid;
    _ = apu;
    _ = wav;
}
