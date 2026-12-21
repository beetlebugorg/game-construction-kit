//! A model of one voice of the SID of the C64, for the sound editor.
//!
//! The voice follows the behavior that the MOS 6581 data sheet gives,
//! at the sample rate of the output, not at the clock of the chip:
//!
//! - The oscillator is a 24-bit phase accumulator. The sawtooth is its
//!   top 12 bits, the triangle folds the accumulator at bit 23, and the
//!   pulse is high while the top 12 bits are below the pulse width.
//!   The noise is a 23-bit shift register (taps 22 and 17) that steps
//!   on each rise of bit 19 of the accumulator, and 8 of its bits make
//!   the output.
//! - The envelope is an 8-bit counter. The attack counts up to 255 in
//!   the time of the attack table. The decay and the release count down
//!   with the time of their table, and the step slows below the levels
//!   93, 54, 26, 14, and 6, as the exponential table of the chip does.
//!   The decay stops at the sustain level, sustain * 17.
//! - The filter is a state-variable filter with two poles, low, band, or
//!   high pass. The cutoff of 0 to 2047 maps to about 30 Hz to 12 kHz,
//!   and the resonance of 0 to 15 lowers the damping.
//! - A pitch sweep moves the frequency from `freq` to `freq_end` over
//!   `sweep_ms` on a log scale, as a program that changes the frequency
//!   registers each frame does, and the pulse width moves from `pw` to
//!   `pw_end` in the same way, on a line.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Wave = enum { triangle, saw, pulse, noise };
pub const FilterMode = enum { none, low, band, high };

/// The attack times of the data sheet, in milliseconds. The decay and
/// the release take 3 times as long.
pub const attack_ms = [16]f64{ 2, 8, 16, 24, 38, 56, 68, 80, 100, 250, 500, 800, 1000, 3000, 5000, 8000 };

pub const Params = struct {
    wave: Wave = .pulse,
    freq: f64 = 440,
    freq_end: f64 = 0,
    sweep_ms: f64 = 0,
    pw: f64 = 2048,
    pw_end: f64 = -1,
    attack: u4 = 0,
    decay: u4 = 9,
    sustain: u4 = 0,
    release: u4 = 0,
    gate_ms: f64 = 200,
    filter: FilterMode = .none,
    cutoff: f64 = 1024,
    resonance: u4 = 0,
    volume: u4 = 15,
    vibrato_hz: f64 = 0,
    vibrato_cents: f64 = 0,
};

/// The length of the sound: the gate and the release, in milliseconds.
pub fn durationMs(p: Params) f64 {
    return @min(p.gate_ms + 3 * attack_ms[p.release] + 10, 10_000);
}

/// The frequency at time `t` ms.
pub fn freqAt(p: Params, t: f64) f64 {
    var f = p.freq;
    if (p.freq_end > 0 and p.sweep_ms > 0) {
        const k = @min(t / p.sweep_ms, 1);
        // A frequency of 0 or less has no ratio: the base is at least 1 Hz.
        const f0 = @max(p.freq, 1);
        f = f0 * std.math.pow(f64, p.freq_end / f0, k);
    }
    if (p.vibrato_hz > 0 and p.vibrato_cents != 0) {
        const c = p.vibrato_cents * @sin(2 * std.math.pi * p.vibrato_hz * t / 1000);
        f *= std.math.pow(f64, 2, c / 1200);
    }
    return std.math.clamp(f, 1, 3995);
}

/// The pulse width at time `t` ms.
pub fn pwAt(p: Params, t: f64) f64 {
    if (p.pw_end < 0 or p.sweep_ms <= 0) return p.pw;
    const k = @min(t / p.sweep_ms, 1);
    return p.pw + (p.pw_end - p.pw) * k;
}

/// The cutoff frequency in Hz of a cutoff register value.
pub fn cutoffHz(cutoff: f64) f64 {
    return 30 + std.math.clamp(cutoff, 0, 2047) * 5.85;
}

/// The envelope generator.
pub const Envelope = struct {
    level: f64 = 0,
    state: enum { attack, decay, release } = .attack,
    p: Params,
    rate: f64,

    fn slow(level: f64) f64 {
        if (level >= 93) return 1;
        if (level >= 54) return 2;
        if (level >= 26) return 4;
        if (level >= 14) return 8;
        if (level >= 6) return 16;
        return 30;
    }

    /// Moves the envelope by one sample. `gate` is true while the gate is on.
    pub fn step(e: *Envelope, gate: bool) f64 {
        if (!gate) e.state = .release;
        switch (e.state) {
            .attack => {
                e.level += 255.0 / (attack_ms[e.p.attack] * e.rate / 1000);
                if (e.level >= 255) {
                    e.level = 255;
                    e.state = .decay;
                }
            },
            .decay => {
                const floor: f64 = @as(f64, @floatFromInt(e.p.sustain)) * 17;
                if (e.level > floor) {
                    // The times of the table are for the full range with
                    // the slow steps; 2.7 is the mean of their effect.
                    e.level -= 255.0 * 2.7 / (3 * attack_ms[e.p.decay] * e.rate / 1000) / slow(e.level);
                    if (e.level < floor) e.level = floor;
                }
            },
            .release => {
                if (e.level > 0) {
                    e.level -= 255.0 * 2.7 / (3 * attack_ms[e.p.release] * e.rate / 1000) / slow(e.level);
                    if (e.level < 0) e.level = 0;
                }
            },
        }
        return e.level / 255;
    }
};

/// The two-pole state-variable filter, run twice for each sample.
pub const Filter = struct {
    low: f64 = 0,
    band: f64 = 0,

    pub fn step(fl: *Filter, mode: FilterMode, in: f64, hz: f64, res: u4, rate: f64) f64 {
        if (mode == .none) return in;
        const f = 2 * @sin(std.math.pi * @min(hz, rate / 4) / (2 * rate));
        const damp = 1.4 - @as(f64, @floatFromInt(res)) * 0.08;
        var high: f64 = 0;
        for (0..2) |_| {
            fl.low += f * fl.band;
            high = in - fl.low - damp * fl.band;
            fl.band += f * high;
        }
        return switch (mode) {
            .low => fl.low,
            .band => fl.band,
            .high => high,
            .none => in,
        };
    }
};

/// The oscillator: the accumulator and the noise register.
pub const Osc = struct {
    acc: u64 = 0,
    lfsr: u32 = 0x7ffff8,

    fn noiseOut(o: Osc) u32 {
        const r = o.lfsr;
        return (((r >> 22) & 1) << 11) | (((r >> 20) & 1) << 10) | (((r >> 16) & 1) << 9) | (((r >> 13) & 1) << 8) |
            (((r >> 11) & 1) << 7) | (((r >> 7) & 1) << 6) | (((r >> 4) & 1) << 5) | (((r >> 2) & 1) << 4);
    }

    /// Moves the accumulator by `inc` (1/2^24 of a cycle each) and gives
    /// the output from -1 to 1.
    pub fn step(o: *Osc, wave: Wave, inc: u64, pw: f64) f64 {
        const before = o.acc;
        o.acc += inc;
        if (wave == .noise) {
            // One step of the register for each rise of bit 19.
            const half: u64 = 1 << 19;
            var rises = ((o.acc + half) >> 20) - ((before + half) >> 20);
            while (rises > 0) : (rises -= 1) {
                const bit = ((o.lfsr >> 22) ^ (o.lfsr >> 17)) & 1;
                o.lfsr = ((o.lfsr << 1) | bit) & 0x7fffff;
            }
        }
        const a: u32 = @intCast(o.acc & 0xffffff);
        const v: u32 = switch (wave) {
            .saw => a >> 12,
            .triangle => ((if (a & 0x800000 != 0) ~a else a) >> 11) & 0xfff,
            .pulse => if (@as(f64, @floatFromInt(a >> 12)) < std.math.clamp(pw, 0, 4095)) 0xfff else 0,
            .noise => o.noiseOut(),
        };
        return (@as(f64, @floatFromInt(v)) - 2048) / 2048;
    }
};

/// The increment of the accumulator for a frequency.
pub fn increment(hz: f64, rate: f64) u64 {
    return @intFromFloat(hz * 16777216.0 / rate);
}

/// Renders the sound to `out`: `durationMs` of samples at `rate`.
pub fn render(p: Params, rate: f64, out: []f32) void {
    var osc: Osc = .{};
    var env: Envelope = .{ .p = p, .rate = rate };
    var fl: Filter = .{};
    const vol = @as(f64, @floatFromInt(p.volume)) / 15;
    for (out, 0..) |*s, n| {
        const t = @as(f64, @floatFromInt(n)) * 1000 / rate;
        const w = osc.step(p.wave, increment(freqAt(p, t), rate), pwAt(p, t));
        const e = env.step(t < p.gate_ms);
        const v = fl.step(p.filter, w * e, cutoffHz(p.cutoff), p.resonance, rate);
        s.* = @floatCast(std.math.clamp(v * vol * 0.8, -1, 1));
    }
}

/// The level of the envelope at each of `out.len` points over the
/// length of the sound, from 0 to 1.
pub fn envelope(p: Params, out: []f64) void {
    const rate = 4000.0;
    var env: Envelope = .{ .p = p, .rate = rate };
    const total = durationMs(p);
    const steps: usize = @intFromFloat(total * rate / 1000);
    var k: usize = 0;
    for (0..steps) |n| {
        const t = @as(f64, @floatFromInt(n)) * 1000 / rate;
        const e = env.step(t < p.gate_ms);
        const want = n * out.len / @max(steps, 1);
        while (k <= want and k < out.len) : (k += 1) out[k] = e;
    }
    while (k < out.len) : (k += 1) out[k] = env.level / 255;
}

/// One cycle of the waveform at the start of the sound, `out.len` points.
pub fn cycle(p: Params, out: []f64) void {
    var osc: Osc = .{};
    // The noise has no cycle: each point is one step of its register.
    const inc: u64 = if (p.wave == .noise) 1 << 20 else @divFloor(@as(u64, 1) << 24, out.len);
    for (out, 0..) |*v, k| v.* = osc.step(p.wave, if (k == 0) 0 else inc, p.pw);
}

test "envelope reaches the top and decays to sustain" {
    var p: Params = .{ .attack = 0, .decay = 0, .sustain = 8, .gate_ms = 100 };
    var env: Envelope = .{ .p = p, .rate = 44100 };
    for (0..44100 / 10) |_| _ = env.step(true);
    try std.testing.expectApproxEqAbs(@as(f64, 8 * 17), env.level, 1);
    p.release = 0;
    for (0..44100) |_| _ = env.step(false);
    try std.testing.expectEqual(@as(f64, 0), env.level);
}

test "render is deterministic and in range" {
    const p: Params = .{ .wave = .noise, .gate_ms = 50, .filter = .low, .cutoff = 600, .resonance = 12 };
    var a: [2000]f32 = undefined;
    var b: [2000]f32 = undefined;
    render(p, 44100, &a);
    render(p, 44100, &b);
    try std.testing.expectEqualSlices(f32, &a, &b);
    for (a) |s| try std.testing.expect(s >= -1 and s <= 1);
}

test "saw cycle rises" {
    var out: [16]f64 = undefined;
    cycle(.{ .wave = .saw }, &out);
    try std.testing.expect(out[15] > out[0]);
}

test "sweep" {
    const p: Params = .{ .freq = 1000, .freq_end = 250, .sweep_ms = 100 };
    try std.testing.expectApproxEqAbs(@as(f64, 500), freqAt(p, 50), 0.01);
    try std.testing.expectApproxEqAbs(@as(f64, 250), freqAt(p, 500), 0.01);
}

test "sweep from a frequency of zero or less stays finite" {
    for ([_]f64{ 0, -1 }) |f| {
        const p: Params = .{ .freq = f, .freq_end = 500, .sweep_ms = 100 };
        const v = freqAt(p, 50);
        try std.testing.expect(std.math.isFinite(v));
        try std.testing.expect(v >= 1 and v <= 3995);
    }
}
