//! The Tcl command `gamekit::ray`: the 3D view of a first person level
//! (`raycast.zig`) for the Levels tab.
//!
//! | Subcommand | Result |
//! |---|---|
//! | `rgba W H ROWS KEYS TEXTURES CAMERA ?SPRITES?` | The view as W * H pixels of RGBA bytes. |
//! | `show PHOTO SCALE W H ROWS KEYS TEXTURES CAMERA ?SPRITES?` | The view in a photo image, each pixel SCALE by SCALE. |
//! | `pick W H ROWS KEYS CAMERA PX PY` | The wall under the pixel: `{x y face dist}`, or empty for the ceiling and the floor. |
//!
//! ROWS is the list of the rows of the `walls` layer: a character for
//! each cell, `.` or a space for a free cell. KEYS is a string of the
//! tile keys in the order of TEXTURES; a key that is not in KEYS draws
//! gray. TEXTURES is a list of `{W H BYTES}`, BYTES the RGBA pixels.
//! CAMERA is `{X Y ANGLE ?CEILING FLOOR?}`: the place in cells, the
//! angle in degrees (0 east, 90 south), and the colors as 0xRRGGBB.
//! SPRITES is a list of `{X Y TEXTURE}`, TEXTURE an index of TEXTURES.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const ztcl = @import("ztcl");
const ztk = @import("ztk");
const ray = @import("raycast.zig");

const Interp = ztcl.Interp;
const Value = ztcl.Value;
const Error = ztcl.Error;
const Cmd = ztcl.interp.Cmd;

pub fn register(it: *Interp) !void {
    try it.register("gamekit::ray", cmdRay);
}

fn eq(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn sizeOf(it: *Interp, v: Value, what: []const u8) Error!usize {
    const n = try it.int(v);
    if (n < 1 or n > 1024) return it.fail("bad {s} {d}: must be 1 to 1024", .{ what, n });
    return @intCast(n);
}

fn mapOf(it: *Interp, rows_v: Value, keys_v: Value) Error!ray.Map {
    const rows = try it.list(rows_v);
    const keys = try it.str(keys_v);
    if (rows.len == 0) return it.fail("the map has no rows", .{});
    var w: usize = 0;
    for (rows) |r| w = @max(w, (try it.str(r)).len);
    if (w == 0) return it.fail("the map has no columns", .{});
    const cells = try it.alloc().alloc(u8, w * rows.len);
    @memset(cells, 0);
    for (rows, 0..) |r, y| {
        for (try it.str(r), 0..) |c, x| {
            if (c == '.' or c == ' ') continue;
            const i = std.mem.indexOfScalar(u8, keys, c) orelse 254;
            cells[y * w + x] = @intCast(@min(i, 254) + 1);
        }
    }
    return .{ .w = w, .h = rows.len, .cells = cells };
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

fn texturesOf(it: *Interp, v: Value) Error![]ray.Texture {
    const items = try it.list(v);
    const out = try it.alloc().alloc(ray.Texture, items.len);
    for (items, 0..) |item, i| {
        const parts = try it.list(item);
        if (parts.len != 3) return it.fail("a texture is {{W H BYTES}}", .{});
        const w = try sizeOf(it, parts[0], "texture width");
        const h = try sizeOf(it, parts[1], "texture height");
        const bytes = try bytesOf(it, parts[2]);
        if (bytes.len != w * h * 4) return it.fail("a texture of {d} x {d} has {d} bytes of RGBA, not {d}", .{ w, h, w * h * 4, bytes.len });
        out[i] = .{ .w = w, .h = h, .rgba = bytes };
    }
    return out;
}

/// A position in tiles: a finite real of at most 1e9, so the cell of it
/// fits the i64 of raycast.zig and the rays stay finite.
fn tileOf(it: *Interp, v: Value, what: []const u8) Error!f64 {
    const x = try it.real(v);
    if (!std.math.isFinite(x) or @abs(x) > 1e9) return it.fail("a {s} position is a finite number of at most 1e9 tiles", .{what});
    return x;
}

fn cameraOf(it: *Interp, v: Value) Error!ray.Camera {
    const p = try it.list(v);
    if (p.len != 3 and p.len != 5) return it.fail("the camera is {{X Y ANGLE ?CEILING FLOOR?}}", .{});
    const angle = try it.real(p[2]);
    if (!std.math.isFinite(angle)) return it.fail("a camera angle is a finite number", .{});
    var cam: ray.Camera = .{ .x = try tileOf(it, p[0], "camera"), .y = try tileOf(it, p[1], "camera"), .angle = angle };
    if (p.len == 5) {
        cam.ceiling = @intCast(std.math.clamp(try it.int(p[3]), 0, 0xffffff));
        cam.floor = @intCast(std.math.clamp(try it.int(p[4]), 0, 0xffffff));
    }
    return cam;
}

fn spritesOf(it: *Interp, v: Value) Error![]ray.Sprite {
    const items = try it.list(v);
    const out = try it.alloc().alloc(ray.Sprite, items.len);
    for (items, 0..) |item, i| {
        const p = try it.list(item);
        if (p.len != 3) return it.fail("a sprite is {{X Y TEXTURE}}", .{});
        const t = try it.int(p[2]);
        if (t < 0) return it.fail("bad texture {d}", .{t});
        out[i] = .{ .x = try tileOf(it, p[0], "sprite"), .y = try tileOf(it, p[1], "sprite"), .texture = @intCast(t) };
    }
    return out;
}

/// Renders the view of args W H ROWS KEYS TEXTURES CAMERA ?SPRITES?.
fn renderView(it: *Interp, args: []const Value) Error!struct { w: usize, h: usize, rgba: []u8 } {
    const w = try sizeOf(it, args[0], "width");
    const h = try sizeOf(it, args[1], "height");
    const map = try mapOf(it, args[2], args[3]);
    const textures = try texturesOf(it, args[4]);
    const cam = try cameraOf(it, args[5]);
    const sprites = if (args.len == 7) try spritesOf(it, args[6]) else &[_]ray.Sprite{};
    const out = try it.alloc().alloc(u8, w * h * 4);
    const depth = try it.alloc().alloc(f64, w);
    ray.render(map, textures, sprites, cam, w, h, out, depth);
    return .{ .w = w, .h = h, .rgba = out };
}

fn cmdRay(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len < 2) return it.fail("wrong # args: should be \"gamekit::ray rgba|show|pick ...\"", .{});
    const sub = try it.str(args[1]);
    if (eq(sub, "rgba")) {
        if (args.len != 8 and args.len != 9) return it.fail("wrong # args: should be \"gamekit::ray rgba W H ROWS KEYS TEXTURES CAMERA ?SPRITES?\"", .{});
        const v = try renderView(it, args[2..]);
        return ztcl.value.newBytes(it.alloc(), v.rgba);
    }
    if (eq(sub, "show")) {
        if (args.len != 10 and args.len != 11) return it.fail("wrong # args: should be \"gamekit::ray show PHOTO SCALE W H ROWS KEYS TEXTURES CAMERA ?SPRITES?\"", .{});
        const name = try it.str(args[2]);
        const scale: usize = @intCast(std.math.clamp(try it.int(args[3]), 1, 6));
        const v = try renderView(it, args[4..]);
        const app = ztk.App.of(it);
        const photo = app.images.find(name) orelse return it.fail("no photo image \"{s}\"", .{name});
        const sw = v.w * scale;
        const sh = v.h * scale;
        const big = try it.alloc().alloc(u8, sw * sh * 4);
        for (0..sh) |y| {
            for (0..sw) |x| {
                @memcpy(big[(y * sw + x) * 4 ..][0..4], v.rgba[((y / scale) * v.w + x / scale) * 4 ..][0..4]);
            }
        }
        const block: ztk.image.Block = .{
            .pixels = big.ptr,
            .width = @intCast(sw),
            .height = @intCast(sh),
            .pitch = @intCast(sw * 4),
            .pixel_size = 4,
            .offset = .{ 0, 1, 2, 3 },
        };
        ztk.image.putBlock(app, photo, block, 0, 0, @intCast(sw), @intCast(sh), false) catch return it.fail("out of memory", .{});
        return .{ .str = "" };
    }
    if (eq(sub, "pick")) {
        if (args.len != 9) return it.fail("wrong # args: should be \"gamekit::ray pick W H ROWS KEYS CAMERA PX PY\"", .{});
        const w = try sizeOf(it, args[2], "width");
        const h = try sizeOf(it, args[3], "height");
        const map = try mapOf(it, args[4], args[5]);
        const cam = try cameraOf(it, args[6]);
        const px = try it.int(args[7]);
        const py = try it.int(args[8]);
        if (px < 0 or py < 0) return .{ .str = "" };
        const hit = ray.pick(map, cam, w, h, @intCast(px), @intCast(py)) orelse return .{ .str = "" };
        if (hit.x < 0 or hit.y < 0 or hit.x >= map.w or hit.y >= map.h) return .{ .str = "" };
        const parts = try it.alloc().alloc(Value, 4);
        parts[0] = .{ .int = hit.x };
        parts[1] = .{ .int = hit.y };
        parts[2] = .{ .str = @tagName(hit.face) };
        parts[3] = .{ .double = @round(hit.dist * 1000) / 1000 };
        return ztcl.value.newList(it.alloc(), parts);
    }
    return it.fail("bad subcommand \"{s}\": must be pick, rgba, or show", .{sub});
}

test {
    _ = ray;
}
