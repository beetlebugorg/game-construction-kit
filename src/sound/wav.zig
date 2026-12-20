//! The WAV file of a sound: RIFF, PCM, 16 bits, one channel.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

/// The bytes of a WAV file of `samples` at `rate` Hz.
pub fn encode(a: std.mem.Allocator, samples: []const f32, rate: u32) ![]u8 {
    const data_len: u32 = @intCast(samples.len * 2);
    const out = try a.alloc(u8, 44 + data_len);
    @memcpy(out[0..4], "RIFF");
    std.mem.writeInt(u32, out[4..8], 36 + data_len, .little);
    @memcpy(out[8..16], "WAVEfmt ");
    std.mem.writeInt(u32, out[16..20], 16, .little);
    std.mem.writeInt(u16, out[20..22], 1, .little);
    std.mem.writeInt(u16, out[22..24], 1, .little);
    std.mem.writeInt(u32, out[24..28], rate, .little);
    std.mem.writeInt(u32, out[28..32], rate * 2, .little);
    std.mem.writeInt(u16, out[32..34], 2, .little);
    std.mem.writeInt(u16, out[34..36], 16, .little);
    @memcpy(out[36..40], "data");
    std.mem.writeInt(u32, out[40..44], data_len, .little);
    for (samples, 0..) |s, i| {
        const v: i16 = @intFromFloat(@round(std.math.clamp(s, -1, 1) * 32767));
        std.mem.writeInt(i16, out[44 + i * 2 ..][0..2], v, .little);
    }
    return out;
}

test "header" {
    const w = try encode(std.testing.allocator, &.{ 0, 1, -1 }, 8000);
    defer std.testing.allocator.free(w);
    try std.testing.expectEqual(@as(usize, 50), w.len);
    try std.testing.expectEqualStrings("RIFF", w[0..4]);
    try std.testing.expectEqual(@as(i16, 32767), std.mem.readInt(i16, w[46..48], .little));
}
