//! The sound output of the Game tab: a ring of 16-bit mono samples that
//! the machine fills after each frame, and a device that plays the ring.
//!
//! The ring has one writer (the thread of the window) and one reader
//! (the thread of the device). Each side moves its own index, with
//! acquire and release order, so neither side waits on a lock. When the
//! ring is empty the device plays silence; when it is full the newest
//! samples are dropped. `fill()` is the count of the samples that wait,
//! and the Game tab runs a frame early or late to keep it near `target`.
//!
//! The device on macOS is an output queue of AudioToolbox (the default
//! output of the system), with 3 buffers of 10 ms that its own thread
//! fills from the ring. Other systems have no device yet, and the ring
//! only counts.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const builtin = @import("builtin");

pub const capacity = 16384;

pub const Ring = struct {
    buf: [capacity]i16 = undefined,
    head: std.atomic.Value(u32) = .init(0),
    tail: std.atomic.Value(u32) = .init(0),

    /// The count of the samples that wait.
    pub fn fill(r: *const Ring) u32 {
        return r.head.load(.acquire) -% r.tail.load(.acquire);
    }

    /// Adds samples; gives the count that fit.
    pub fn push(r: *Ring, in: []const i16) usize {
        const head = r.head.load(.monotonic);
        const room = capacity - (head -% r.tail.load(.acquire));
        const n: u32 = @intCast(@min(in.len, room));
        for (0..n) |i| r.buf[(head +% @as(u32, @intCast(i))) % capacity] = in[i];
        r.head.store(head +% n, .release);
        return n;
    }

    /// Takes samples into `out`, and silence after the end of the ring.
    /// Gives the count of real samples.
    pub fn pop(r: *Ring, out: []i16) usize {
        const tail = r.tail.load(.monotonic);
        const avail = r.head.load(.acquire) -% tail;
        const n: u32 = @intCast(@min(out.len, avail));
        for (0..n) |i| out[i] = r.buf[(tail +% @as(u32, @intCast(i))) % capacity];
        @memset(out[n..], 0);
        r.tail.store(tail +% n, .release);
        return n;
    }

    pub fn clear(r: *Ring) void {
        r.tail.store(r.head.load(.acquire), .release);
    }
};

pub const Output = struct {
    ring: Ring = .{},
    rate: u32 = 48000,
    device: Device = .{},
    on: bool = false,

    /// Starts the device at `rate`. False when the system has no device.
    pub fn start(o: *Output, rate: u32) bool {
        if (o.on and o.rate == rate) return true;
        o.stop();
        o.rate = rate;
        o.ring.clear();
        o.on = o.device.start(o);
        return o.on;
    }

    pub fn stop(o: *Output) void {
        if (o.on) o.device.stop();
        o.on = false;
    }

    /// The samples of 40 ms: enough to cover a late frame of the window.
    pub fn target(o: *const Output) u32 {
        return o.rate / 25;
    }
};

const Device = if (builtin.os.tag == .macos) MacDevice else NoDevice;

const NoDevice = struct {
    fn start(_: *NoDevice, _: *Output) bool {
        return false;
    }
    fn stop(_: *NoDevice) void {}
};

/// AudioToolbox: AudioQueue.h of the macOS SDK.
const aq = struct {
    const AudioStreamBasicDescription = extern struct {
        mSampleRate: f64,
        mFormatID: u32,
        mFormatFlags: u32,
        mBytesPerPacket: u32,
        mFramesPerPacket: u32,
        mBytesPerFrame: u32,
        mChannelsPerFrame: u32,
        mBitsPerChannel: u32,
        mReserved: u32,
    };
    const AudioQueueBuffer = extern struct {
        mAudioDataBytesCapacity: u32,
        mAudioData: *anyopaque,
        mAudioDataByteSize: u32,
        mUserData: ?*anyopaque,
        mPacketDescriptionCapacity: u32,
        mPacketDescriptions: ?*anyopaque,
        mPacketDescriptionCount: u32,
    };
    const Queue = *opaque {};
    const Callback = *const fn (?*anyopaque, Queue, *AudioQueueBuffer) callconv(.c) void;
    const kAudioFormatLinearPCM: u32 = 0x6C70636D; // 'lpcm'
    const kLinearPCMFormatFlagIsSignedInteger: u32 = 1 << 2;
    const kLinearPCMFormatFlagIsPacked: u32 = 1 << 3;
    extern "c" fn AudioQueueNewOutput(format: *const AudioStreamBasicDescription, cb: Callback, user: ?*anyopaque, run_loop: ?*anyopaque, mode: ?*anyopaque, flags: u32, out: *?Queue) i32;
    extern "c" fn AudioQueueAllocateBuffer(q: Queue, size: u32, out: **AudioQueueBuffer) i32;
    extern "c" fn AudioQueueEnqueueBuffer(q: Queue, b: *AudioQueueBuffer, n: u32, descs: ?*anyopaque) i32;
    extern "c" fn AudioQueueStart(q: Queue, time: ?*anyopaque) i32;
    extern "c" fn AudioQueueDispose(q: Queue, immediate: u8) i32;
};

const MacDevice = struct {
    queue: ?aq.Queue = null,

    const buffers = 3;

    fn start(d: *MacDevice, o: *Output) bool {
        const fmt: aq.AudioStreamBasicDescription = .{
            .mSampleRate = @floatFromInt(o.rate),
            .mFormatID = aq.kAudioFormatLinearPCM,
            .mFormatFlags = aq.kLinearPCMFormatFlagIsSignedInteger | aq.kLinearPCMFormatFlagIsPacked,
            .mBytesPerPacket = 2,
            .mFramesPerPacket = 1,
            .mBytesPerFrame = 2,
            .mChannelsPerFrame = 1,
            .mBitsPerChannel = 16,
            .mReserved = 0,
        };
        var q: ?aq.Queue = null;
        if (aq.AudioQueueNewOutput(&fmt, callback, o, null, null, 0, &q) != 0 or q == null) return false;
        // 10 ms a buffer.
        const bytes: u32 = (o.rate / 100) * 2;
        for (0..buffers) |_| {
            var b: *aq.AudioQueueBuffer = undefined;
            if (aq.AudioQueueAllocateBuffer(q.?, bytes, &b) != 0) {
                _ = aq.AudioQueueDispose(q.?, 1);
                return false;
            }
            callback(o, q.?, b);
        }
        if (aq.AudioQueueStart(q.?, null) != 0) {
            _ = aq.AudioQueueDispose(q.?, 1);
            return false;
        }
        d.queue = q;
        return true;
    }

    fn stop(d: *MacDevice) void {
        if (d.queue) |q| _ = aq.AudioQueueDispose(q, 1);
        d.queue = null;
    }

    fn callback(user: ?*anyopaque, q: aq.Queue, b: *aq.AudioQueueBuffer) callconv(.c) void {
        const o: *Output = @ptrCast(@alignCast(user.?));
        const n = b.mAudioDataBytesCapacity / 2;
        const out: [*]i16 = @ptrCast(@alignCast(b.mAudioData));
        _ = o.ring.pop(out[0..n]);
        b.mAudioDataByteSize = n * 2;
        _ = aq.AudioQueueEnqueueBuffer(q, b, 0, null);
    }
};

test "the ring keeps the order and pads with silence" {
    var r: Ring = .{};
    try std.testing.expectEqual(@as(usize, 3), r.push(&.{ 1, 2, 3 }));
    try std.testing.expectEqual(@as(u32, 3), r.fill());
    var out: [5]i16 = undefined;
    try std.testing.expectEqual(@as(usize, 3), r.pop(&out));
    try std.testing.expectEqualSlices(i16, &.{ 1, 2, 3, 0, 0 }, &out);
    try std.testing.expectEqual(@as(u32, 0), r.fill());
}

test "a full ring drops the newest samples" {
    var r: Ring = .{};
    var big: [capacity + 10]i16 = @splat(7);
    try std.testing.expectEqual(@as(usize, capacity), r.push(&big));
    try std.testing.expectEqual(@as(usize, 0), r.push(&.{1}));
}
