//! A model of one channel of the APU of the NES (the 2A03, NTSC), for
//! the sound editor.
//!
//! The model follows the registers of the APU, at the sample rate of the
//! output:
//!
//! - A pulse channel plays a sequence of 8 steps with a duty of 12.5,
//!   25, 50, or 75%, at CPU / (16 * (timer + 1)) Hz. The frequency of the
//!   file goes to the nearest timer value, so the pitch has the steps of
//!   the real chip.
//! - The triangle plays a sequence of 32 steps (15 down to 0, then 0 up
//!   to 15) at CPU / (32 * (timer + 1)) Hz, with no volume control.
//! - The noise is a 15-bit shift register. It steps at CPU / period,
//!   with the 16 periods of the NTSC table, and its feedback is bit 0
//!   with bit 1, or with bit 6 in the short mode.
//! - The volume is constant, or the envelope decays from 15 to 0 by one
//!   step for each `envelope + 1` quarter frames (240 Hz), and loops
//!   with `loop 1`.
//! - The sweep of a pulse channel adds or subtracts `timer >> shift` to
//!   the timer each `sweep_period + 1` half frames (120 Hz), and mutes
//!   the channel when the timer goes below 8 or above $7FF.
//! - The length is the time of the length counter in milliseconds, 0 for
//!   the whole sound.
//!
//! A one-pole high pass removes the DC offset, as the output stage of
//! the console does.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const cpu_hz = 1_789_773.0;

pub const Channel = enum { pulse1, pulse2, triangle, noise };

pub const noise_periods = [16]f64{ 4, 8, 16, 32, 64, 96, 128, 160, 202, 254, 380, 508, 762, 1016, 2034, 4068 };

const duty_table = [4][8]u1{
    .{ 0, 1, 0, 0, 0, 0, 0, 0 },
    .{ 0, 1, 1, 0, 0, 0, 0, 0 },
    .{ 0, 1, 1, 1, 1, 0, 0, 0 },
    .{ 1, 0, 0, 1, 1, 1, 1, 1 },
};

pub const Params = struct {
    channel: Channel = .pulse1,
    duty: u2 = 2,
    freq: f64 = 440,
    noise_period: u4 = 8,
    noise_short: bool = false,
    volume: u4 = 15,
    constant: bool = true,
    envelope: u4 = 4,
    loop: bool = false,
    sweep: bool = false,
    sweep_period: u3 = 0,
    sweep_negate: bool = false,
    sweep_shift: u3 = 0,
    length_ms: f64 = 0,
    duration_ms: f64 = 400,
};

pub fn durationMs(p: Params) f64 {
    return std.math.clamp(p.duration_ms, 1, 10_000);
}

/// The timer value of a frequency, as a program computes it.
pub fn timerOf(p: Params) u32 {
    const div: f64 = if (p.channel == .triangle) 32 else 16;
    const t = @round(cpu_hz / (div * @max(p.freq, 1))) - 1;
    return @intFromFloat(std.math.clamp(t, 0, 2047));
}

/// The frequency that a timer value plays.
pub fn freqOfTimer(ch: Channel, timer: u32) f64 {
    const div: f64 = if (ch == .triangle) 32 else 16;
    return cpu_hz / (div * @as(f64, @floatFromInt(timer + 1)));
}

/// The state of the channel from one sample to the next.
pub const State = struct {
    p: Params,
    rate: f64,
    timer: u32,
    phase: f64 = 0,
    lfsr: u16 = 1,
    noise_acc: f64 = 0,
    decay: u4 = 15,
    env_div: u32 = 0,
    sweep_div: u32 = 0,
    muted: bool = false,
    frame_acc: f64 = 0,
    quarter: u32 = 0,

    pub fn init(p: Params, rate: f64) State {
        return .{ .p = p, .rate = rate, .timer = timerOf(p) };
    }

    fn quarterFrame(s: *State) void {
        if (s.env_div == 0) {
            s.env_div = s.p.envelope;
            if (s.decay > 0) {
                s.decay -= 1;
            } else if (s.p.loop) s.decay = 15;
        } else s.env_div -= 1;
        s.quarter += 1;
        if (s.quarter % 2 == 0) s.halfFrame();
    }

    fn halfFrame(s: *State) void {
        if (!s.p.sweep or s.muted or s.p.channel == .triangle or s.p.channel == .noise) return;
        if (s.sweep_div == 0) {
            s.sweep_div = s.p.sweep_period;
            if (s.p.sweep_shift > 0) {
                const change = s.timer >> s.p.sweep_shift;
                if (s.p.sweep_negate) {
                    const extra: u32 = if (s.p.channel == .pulse1) 1 else 0;
                    s.timer = if (s.timer > change + extra) s.timer - change - extra else 0;
                } else s.timer = @min(s.timer + change, 0x800);
            }
        } else s.sweep_div -= 1;
        if (s.timer < 8 or s.timer > 0x7ff) s.muted = true;
    }

    /// The volume of the envelope, 0 to 15.
    pub fn volume(s: State) f64 {
        return @floatFromInt(if (s.p.constant) s.p.volume else s.decay);
    }

    /// One sample, from 0 to 1, before the high pass.
    pub fn step(s: *State, t_ms: f64) f64 {
        s.frame_acc += 240.0 / s.rate;
        while (s.frame_acc >= 1) : (s.frame_acc -= 1) s.quarterFrame();
        if (s.p.length_ms > 0 and t_ms >= s.p.length_ms) return 0;
        switch (s.p.channel) {
            .pulse1, .pulse2 => {
                if (s.muted) return 0;
                s.phase += freqOfTimer(s.p.channel, s.timer) / s.rate;
                s.phase -= @floor(s.phase);
                const k: usize = @intFromFloat(s.phase * 8);
                return @as(f64, @floatFromInt(duty_table[s.p.duty][k])) * s.volume() / 15;
            },
            .triangle => {
                s.phase += freqOfTimer(.triangle, s.timer) / s.rate;
                s.phase -= @floor(s.phase);
                const k: usize = @intFromFloat(s.phase * 32);
                const v: f64 = @floatFromInt(if (k < 16) 15 - k else k - 16);
                return v / 15;
            },
            .noise => {
                s.noise_acc += cpu_hz / noise_periods[s.p.noise_period] / s.rate;
                while (s.noise_acc >= 1) : (s.noise_acc -= 1) {
                    const tap: u4 = if (s.p.noise_short) 6 else 1;
                    const bit = (s.lfsr ^ (s.lfsr >> tap)) & 1;
                    s.lfsr = (s.lfsr >> 1) | (bit << 14);
                }
                return if (s.lfsr & 1 == 0) s.volume() / 15 else 0;
            },
        }
    }
};

/// Renders the sound to `out` at `rate`.
pub fn render(p: Params, rate: f64, out: []f32) void {
    var s: State = .init(p, rate);
    var prev_in: f64 = 0;
    var prev_out: f64 = 0;
    for (out, 0..) |*o, n| {
        const t = @as(f64, @floatFromInt(n)) * 1000 / rate;
        const x = s.step(t);
        const y = x - prev_in + 0.996 * prev_out;
        prev_in = x;
        prev_out = y;
        o.* = @floatCast(std.math.clamp(y * 0.8, -1, 1));
    }
}

/// The volume of the channel at each of `out.len` points over the
/// sound, from 0 to 1.
pub fn envelope(p: Params, out: []f64) void {
    const rate = 4000.0;
    var s: State = .init(p, rate);
    const steps: usize = @intFromFloat(durationMs(p) * rate / 1000);
    var k: usize = 0;
    for (0..steps) |n| {
        const t = @as(f64, @floatFromInt(n)) * 1000 / rate;
        _ = s.step(t);
        var v = if (p.channel == .triangle) 1 else s.volume() / 15;
        if (p.length_ms > 0 and t >= p.length_ms) v = 0;
        if (s.muted) v = 0;
        const want = n * out.len / @max(steps, 1);
        while (k <= want and k < out.len) : (k += 1) out[k] = v;
    }
    while (k < out.len) : (k += 1) out[k] = 0;
}

/// The frequency at each of `out.len` points over the sound, in Hz.
pub fn pitch(p: Params, out: []f64) void {
    const rate = 4000.0;
    var s: State = .init(p, rate);
    const steps: usize = @intFromFloat(durationMs(p) * rate / 1000);
    var k: usize = 0;
    for (0..steps) |n| {
        _ = s.step(@as(f64, @floatFromInt(n)) * 1000 / rate);
        const f = if (p.channel == .noise) cpu_hz / noise_periods[p.noise_period] / 93 else freqOfTimer(p.channel, s.timer);
        const want = n * out.len / @max(steps, 1);
        while (k <= want and k < out.len) : (k += 1) out[k] = f;
    }
    while (k < out.len) : (k += 1) out[k] = if (k > 0) out[k - 1] else 0;
}

/// One cycle of the waveform, `out.len` points from -1 to 1.
pub fn cycle(p: Params, out: []f64) void {
    for (out, 0..) |*v, n| {
        const ph = @as(f64, @floatFromInt(n)) / @as(f64, @floatFromInt(out.len));
        v.* = switch (p.channel) {
            .pulse1, .pulse2 => @as(f64, @floatFromInt(duty_table[p.duty][@intFromFloat(ph * 8)])) * 2 - 1,
            .triangle => blk: {
                const k: usize = @intFromFloat(ph * 32);
                break :blk @as(f64, @floatFromInt(if (k < 16) 15 - k else k - 16)) / 7.5 - 1;
            },
            .noise => 0,
        };
    }
    if (p.channel == .noise) {
        var s: State = .init(p, 44100);
        for (out) |*v| v.* = s.step(0) * 2 - 1;
    }
}

test "timer of A4" {
    const p: Params = .{ .freq = 440 };
    try std.testing.expectEqual(@as(u32, 253), timerOf(p));
}

test "decay envelope falls" {
    const p: Params = .{ .constant = false, .envelope = 2, .duration_ms = 400 };
    var out: [20]f64 = undefined;
    envelope(p, &out);
    try std.testing.expect(out[0] > out[19]);
}

test "sweep up mutes" {
    const p: Params = .{ .freq = 200, .sweep = true, .sweep_shift = 1, .duration_ms = 500 };
    var s: State = .init(p, 4000);
    for (0..2000) |n| _ = s.step(@as(f64, @floatFromInt(n)) / 4);
    try std.testing.expect(s.muted);
}
