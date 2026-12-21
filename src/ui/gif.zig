//! An animated GIF from frames of RGBA pixels, for the short films of
//! the docs (tools/docs/shots.tcl).
//!
//! All the frames share one global color table. A picture of the window
//! has few colors, so the table holds each color as it is when the
//! frames have 256 colors or fewer; with more, each color goes to the
//! nearest of a cube of 6 x 7 x 6 levels (252 colors). Each frame is a
//! whole image with its delay, and the file loops (the NETSCAPE2.0
//! extension).
//!
//! The pixels go through LZW as the GIF format wants it: codes start at
//! 9 bits after the clear code and the end code, a table maps a known
//! string and the next index to its code, the width of a code grows when
//! the next code needs one more bit, and at 4096 codes a clear code
//! starts over. The codes go out least significant bit first, in
//! sub-blocks of at most 255 bytes.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Frame = struct {
    width: usize,
    height: usize,
    /// width * height pixels of RGBA; the alpha is not used.
    rgba: []const u8,
};

const Palette = struct {
    colors: [256][3]u8 = undefined,
    len: usize = 0,
    exact: std.AutoHashMap(u24, u8),
    cube: bool = false,

    fn index(self: *Palette, p: []const u8) u8 {
        if (self.cube) return cubeIndex(p);
        const key: u24 = @as(u24, p[0]) << 16 | @as(u24, p[1]) << 8 | p[2];
        return self.exact.get(key).?;
    }
};

fn level(v: u8, n: u32) u32 {
    return (@as(u32, v) * (n - 1) + 127) / 255;
}

fn cubeIndex(p: []const u8) u8 {
    return @intCast(level(p[0], 6) * 42 + level(p[1], 7) * 6 + level(p[2], 6));
}

fn makePalette(gpa: std.mem.Allocator, frames: []const Frame) !Palette {
    var pal: Palette = .{ .exact = std.AutoHashMap(u24, u8).init(gpa) };
    errdefer pal.exact.deinit();
    outer: for (frames) |f| {
        var i: usize = 0;
        while (i < f.width * f.height) : (i += 1) {
            const p = f.rgba[i * 4 ..][0..3];
            const key: u24 = @as(u24, p[0]) << 16 | @as(u24, p[1]) << 8 | p[2];
            const got = try pal.exact.getOrPut(key);
            if (got.found_existing) continue;
            if (pal.len == 256) {
                pal.cube = true;
                break :outer;
            }
            got.value_ptr.* = @intCast(pal.len);
            pal.colors[pal.len] = .{ p[0], p[1], p[2] };
            pal.len += 1;
        }
    }
    if (pal.cube) {
        pal.len = 252;
        for (0..252) |i| {
            const r: u32 = @intCast(i / 42);
            const g: u32 = @intCast(i / 6 % 7);
            const b: u32 = @intCast(i % 6);
            pal.colors[i] = .{ @intCast(r * 255 / 5), @intCast(g * 255 / 6), @intCast(b * 255 / 5) };
        }
    }
    return pal;
}

const BitWriter = struct {
    out: *std.ArrayList(u8),
    gpa: std.mem.Allocator,
    block: [255]u8 = undefined,
    n: usize = 0,
    acc: u32 = 0,
    bits: u5 = 0,

    fn byte(self: *BitWriter, b: u8) !void {
        self.block[self.n] = b;
        self.n += 1;
        if (self.n == 255) try self.flushBlock();
    }

    fn flushBlock(self: *BitWriter) !void {
        if (self.n == 0) return;
        try self.out.append(self.gpa, @intCast(self.n));
        try self.out.appendSlice(self.gpa, self.block[0..self.n]);
        self.n = 0;
    }

    fn code(self: *BitWriter, c: u32, width: u5) !void {
        self.acc |= c << self.bits;
        self.bits += width;
        while (self.bits >= 8) {
            try self.byte(@intCast(self.acc & 0xff));
            self.acc >>= 8;
            self.bits -= 8;
        }
    }

    fn finish(self: *BitWriter) !void {
        if (self.bits > 0) try self.byte(@intCast(self.acc & 0xff));
        self.acc = 0;
        self.bits = 0;
        try self.flushBlock();
        try self.out.append(self.gpa, 0);
    }
};

/// The LZW data of the indexes, with 8 as the minimum code size.
fn lzw(gpa: std.mem.Allocator, out: *std.ArrayList(u8), idx: []const u8) !void {
    const clear: u32 = 256;
    const end: u32 = 257;
    var table = std.AutoHashMap(u32, u32).init(gpa);
    defer table.deinit();
    var w: BitWriter = .{ .out = out, .gpa = gpa };
    var next: u32 = 258;
    var width: u5 = 9;
    try w.code(clear, width);
    if (idx.len == 0) {
        try w.code(end, width);
        return w.finish();
    }
    var cur: u32 = idx[0];
    for (idx[1..]) |k| {
        const key = cur << 8 | k;
        if (table.get(key)) |c| {
            cur = c;
            continue;
        }
        try w.code(cur, width);
        if (next < 4096) {
            try table.put(key, next);
            next += 1;
            if (next > (@as(u32, 1) << width) and width < 12) width += 1;
        } else {
            try w.code(clear, width);
            table.clearRetainingCapacity();
            next = 258;
            width = 9;
        }
        cur = k;
    }
    try w.code(cur, width);
    try w.code(end, width);
    try w.finish();
}

/// The bytes of a GIF of FRAMES, each shown `delay_cs` hundredths of a
/// second. All the frames have the size of the first.
pub fn encode(gpa: std.mem.Allocator, frames: []const Frame, delay_cs: u16) ![]u8 {
    if (frames.len == 0) return error.NoFrames;
    const fw = frames[0].width;
    const fh = frames[0].height;
    for (frames) |f| if (f.width != fw or f.height != fh) return error.SizeDiffers;
    // The logical screen size of a GIF is two bytes each.
    if (fw > 0xffff or fh > 0xffff) return error.TooLarge;
    var pal = try makePalette(gpa, frames);
    defer pal.exact.deinit();
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.appendSlice(gpa, "GIF89a");
    var hdr: [7]u8 = undefined;
    std.mem.writeInt(u16, hdr[0..2], @intCast(fw), .little);
    std.mem.writeInt(u16, hdr[2..4], @intCast(fh), .little);
    hdr[4] = 0xf7; // a global table of 256 colors, 8 bits of color
    hdr[5] = 0;
    hdr[6] = 0;
    try out.appendSlice(gpa, &hdr);
    for (0..256) |i| {
        const c = if (i < pal.len) pal.colors[i] else [3]u8{ 0, 0, 0 };
        try out.appendSlice(gpa, &c);
    }
    try out.appendSlice(gpa, &.{ 0x21, 0xff, 11 });
    try out.appendSlice(gpa, "NETSCAPE2.0");
    try out.appendSlice(gpa, &.{ 3, 1, 0, 0, 0 });
    const idx = try gpa.alloc(u8, fw * fh);
    defer gpa.free(idx);
    for (frames) |f| {
        var gce = [_]u8{ 0x21, 0xf9, 4, 0x04, 0, 0, 0, 0 };
        std.mem.writeInt(u16, gce[4..6], delay_cs, .little);
        try out.appendSlice(gpa, &gce);
        var desc = [_]u8{ 0x2c, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
        std.mem.writeInt(u16, desc[5..7], @intCast(fw), .little);
        std.mem.writeInt(u16, desc[7..9], @intCast(fh), .little);
        try out.appendSlice(gpa, &desc);
        for (0..fw * fh) |i| idx[i] = pal.index(f.rgba[i * 4 ..][0..3]);
        try out.append(gpa, 8);
        try lzw(gpa, &out, idx);
    }
    try out.append(gpa, 0x3b);
    return out.toOwnedSlice(gpa);
}

/// Decodes the LZW data of `encode` back to indexes, for the test.
fn unlzw(gpa: std.mem.Allocator, data: []const u8, n: usize) ![]u8 {
    var bytes: std.ArrayList(u8) = .empty;
    defer bytes.deinit(gpa);
    var i: usize = 0;
    while (data[i] != 0) {
        try bytes.appendSlice(gpa, data[i + 1 ..][0..data[i]]);
        i += 1 + @as(usize, data[i]);
    }
    var dict: std.ArrayList([]const u8) = .empty;
    defer {
        for (dict.items[258..]) |s| gpa.free(s);
        dict.deinit(gpa);
    }
    var singles: [256]u8 = undefined;
    for (0..256) |k| singles[k] = @intCast(k);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    var pos: usize = 0;
    var width: u5 = 9;
    var prev: ?[]const u8 = null;
    const reset = struct {
        fn f(d: *std.ArrayList([]const u8), g: std.mem.Allocator, s: *const [256]u8) !void {
            for (d.items[@min(258, d.items.len)..]) |x| g.free(x);
            d.clearRetainingCapacity();
            for (0..256) |k| try d.append(g, s[k .. k + 1]);
            try d.append(g, "");
            try d.append(g, "");
        }
    }.f;
    try reset(&dict, gpa, &singles);
    while (true) {
        var c: u32 = 0;
        for (0..width) |b| {
            const bit = (bytes.items[(pos + b) / 8] >> @intCast((pos + b) % 8)) & 1;
            c |= @as(u32, bit) << @intCast(b);
        }
        pos += width;
        if (c == 256) {
            try reset(&dict, gpa, &singles);
            width = 9;
            prev = null;
            continue;
        }
        if (c == 257) break;
        var entry: []const u8 = undefined;
        if (c < dict.items.len) {
            entry = dict.items[c];
        } else {
            const p = prev.?;
            const s = try gpa.alloc(u8, p.len + 1);
            @memcpy(s[0..p.len], p);
            s[p.len] = p[0];
            entry = s;
        }
        try out.appendSlice(gpa, entry);
        if (prev) |p| {
            if (c >= dict.items.len) {
                try dict.append(gpa, entry);
            } else {
                const s = try gpa.alloc(u8, p.len + 1);
                @memcpy(s[0..p.len], p);
                s[p.len] = entry[0];
                try dict.append(gpa, s);
            }
            if (dict.items.len >= (@as(usize, 1) << width) and width < 12) width += 1;
        }
        prev = entry;
    }
    std.debug.assert(out.items.len == n);
    return out.toOwnedSlice(gpa);
}

test "lzw: the indexes come back" {
    const gpa = std.testing.allocator;
    var idx: [5000]u8 = undefined;
    var seed: u32 = 7;
    for (&idx, 0..) |*b, i| {
        seed = seed *% 1103515245 +% 12345;
        b.* = if (i % 50 < 30) @intCast(i / 400) else @intCast(seed >> 24);
    }
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    try lzw(gpa, &out, &idx);
    const back = try unlzw(gpa, out.items, idx.len);
    defer gpa.free(back);
    try std.testing.expectEqualSlices(u8, &idx, back);
}

test "encode refuses a frame that a GIF cannot hold" {
    const gpa = std.testing.allocator;
    const px = try gpa.alloc(u8, 65536 * 4);
    defer gpa.free(px);
    @memset(px, 0);
    try std.testing.expectError(error.TooLarge, encode(gpa, &.{.{ .width = 65536, .height = 1, .rgba = px }}, 1));
}

test "encode frees its palette when memory runs out" {
    const px = [_]u8{ 1, 2, 3, 255, 4, 5, 6, 255, 7, 8, 9, 255 };
    var n: usize = 0;
    while (n < 40) : (n += 1) {
        var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = n });
        const gpa = failing.allocator();
        if (encode(gpa, &.{.{ .width = 3, .height = 1, .rgba = &px }}, 1)) |out| {
            gpa.free(out);
        } else |e| {
            try std.testing.expectEqual(error.OutOfMemory, e);
        }
    }
}

test "encode: the header, the table, and the frames" {
    const gpa = std.testing.allocator;
    const red = [_]u8{ 255, 0, 0, 255 } ++ [_]u8{ 0, 0, 255, 255 };
    const frames = [_]Frame{ .{ .width = 2, .height = 1, .rgba = &red }, .{ .width = 2, .height = 1, .rgba = &red } };
    const g = try encode(gpa, &frames, 50);
    defer gpa.free(g);
    try std.testing.expectEqualStrings("GIF89a", g[0..6]);
    try std.testing.expectEqual(@as(u16, 2), std.mem.readInt(u16, g[6..8], .little));
    // The first two colors of the table: red, then blue.
    try std.testing.expectEqualSlices(u8, &.{ 255, 0, 0, 0, 0, 255 }, g[13..19]);
    try std.testing.expectEqual(@as(u8, 0x3b), g[g.len - 1]);
    try std.testing.expectEqual(@as(usize, 2), std.mem.count(u8, g, &.{ 0x21, 0xf9, 4 }));
}
