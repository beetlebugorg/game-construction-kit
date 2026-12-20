//! The 3D view of a first person level: a raycaster on a grid of cells.
//!
//! The map is a grid of cells; a cell is free (0) or a wall with a
//! texture (1 to N, the texture N - 1). The camera stands at a point of
//! the grid, in cells, and looks at an angle (0 is east, 90 is south,
//! as the rows of the map go down). For each column of the picture, a
//! ray goes from the camera through the column of the view plane, and a
//! digital differential analyzer (DDA) steps it from one cell edge to
//! the next, on x or on y, whichever is nearer, until it reaches a wall.
//! The distance along the view direction (not along the ray) gives the
//! height of the wall in that column, so the walls stay straight with
//! no fish eye. The point where the ray meets the wall gives the column
//! of the texture. Ceiling and floor are flat colors, and the faces on
//! the x sides are darker, so the corners show.
//!
//! The objects are sprites that always face the camera. After the
//! walls, each sprite is drawn from the far one to the near one, a
//! column at a time, only where it is nearer than the wall of that
//! column (the depth of each column is kept). A pixel with alpha 0 in
//! the texture of a sprite is clear.
//!
//! `pick` runs the ray of one column and says which wall cell, and
//! which face of it, is under a pixel, for the "point at it" of the
//! editor.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");

pub const Map = struct {
    w: usize,
    h: usize,
    /// w * h cells, row by row: 0 free, else 1 + the texture.
    cells: []const u8,

    pub fn at(self: Map, x: i64, y: i64) u8 {
        // Out of the map is a wall of texture 0, so a ray always ends.
        if (x < 0 or y < 0 or x >= self.w or y >= self.h) return 1;
        return self.cells[@as(usize, @intCast(y)) * self.w + @as(usize, @intCast(x))];
    }
};

pub const Texture = struct {
    w: usize,
    h: usize,
    /// w * h pixels of RGBA.
    rgba: []const u8,
};

pub const Camera = struct {
    x: f64,
    y: f64,
    /// Degrees: 0 east, 90 south.
    angle: f64,
    /// The width of the view, in degrees.
    fov: f64 = 66,
    ceiling: u32 = 0x303040,
    floor: u32 = 0x505050,
};

pub const Sprite = struct {
    x: f64,
    y: f64,
    texture: usize,
};

/// The face of a wall cell that a ray meets: the side it looks out of.
pub const Face = enum { north, east, south, west };

pub const Hit = struct {
    x: i64,
    y: i64,
    face: Face,
    /// The distance along the view direction, in cells.
    dist: f64,
    /// Where on the face, 0 to 1, from the left of the face as seen.
    u: f64,
    /// The cell value: 1 + the texture.
    cell: u8,
};

fn rad(deg: f64) f64 {
    return deg * std.math.pi / 180.0;
}

/// The direction of the ray of column `col` of `w`, not normalized: the
/// view direction plus a part of the view plane.
fn rayDir(cam: Camera, col: usize, w: usize) [2]f64 {
    const a = rad(cam.angle);
    const dx = @cos(a);
    const dy = @sin(a);
    const half = @tan(rad(cam.fov) / 2.0);
    // The plane is at right angles to the direction, to the right.
    const px = -dy * half;
    const py = dx * half;
    const t = 2.0 * (@as(f64, @floatFromInt(col)) + 0.5) / @as(f64, @floatFromInt(w)) - 1.0;
    return .{ dx + px * t, dy + py * t };
}

/// Steps a ray from (x, y) along (rx, ry) to the first wall. The
/// distance is in units of the length of (rx, ry), so with the ray of a
/// column it is the distance along the view direction.
pub fn cast(map: Map, x: f64, y: f64, rx: f64, ry: f64) ?Hit {
    var mx: i64 = @intFromFloat(@floor(x));
    var my: i64 = @intFromFloat(@floor(y));
    const inf = std.math.inf(f64);
    const ddx = if (rx == 0) inf else @abs(1.0 / rx);
    const ddy = if (ry == 0) inf else @abs(1.0 / ry);
    const sx: i64 = if (rx < 0) -1 else 1;
    const sy: i64 = if (ry < 0) -1 else 1;
    var tx = if (rx < 0) (x - @as(f64, @floatFromInt(mx))) * ddx else (@as(f64, @floatFromInt(mx)) + 1.0 - x) * ddx;
    var ty = if (ry < 0) (y - @as(f64, @floatFromInt(my))) * ddy else (@as(f64, @floatFromInt(my)) + 1.0 - y) * ddy;
    var on_x = false;
    var steps: usize = 0;
    const limit = 2 * (map.w + map.h) + 4;
    while (steps < limit) : (steps += 1) {
        if (tx < ty) {
            tx += ddx;
            mx += sx;
            on_x = true;
        } else {
            ty += ddy;
            my += sy;
            on_x = false;
        }
        const c = map.at(mx, my);
        if (c == 0) continue;
        const dist = if (on_x) tx - ddx else ty - ddy;
        var u: f64 = undefined;
        var face: Face = undefined;
        if (on_x) {
            const wy = y + dist * ry;
            u = wy - @floor(wy);
            face = if (sx > 0) .west else .east;
            if (face == .east) u = 1.0 - u;
        } else {
            const wx = x + dist * rx;
            u = wx - @floor(wx);
            face = if (sy > 0) .north else .south;
            if (face == .north) u = 1.0 - u;
        }
        return .{ .x = mx, .y = my, .face = face, .dist = @max(dist, 1e-6), .u = u, .cell = c };
    }
    return null;
}

/// The rows of the wall of a hit in a picture of height `h`: the top
/// (may be below 0) and the height.
fn span(dist: f64, h: usize) struct { top: f64, len: f64 } {
    const fh: f64 = @floatFromInt(h);
    const len = fh / dist;
    return .{ .top = (fh - len) / 2.0, .len = len };
}

/// Three quarters of each channel.
fn shade(rgb: u32) u32 {
    const r = (rgb >> 16 & 0xff) * 3 / 4;
    const g = (rgb >> 8 & 0xff) * 3 / 4;
    const b = (rgb & 0xff) * 3 / 4;
    return r << 16 | g << 8 | b;
}

fn put(out: []u8, i: usize, rgb: u32) void {
    out[i] = @intCast(rgb >> 16 & 0xff);
    out[i + 1] = @intCast(rgb >> 8 & 0xff);
    out[i + 2] = @intCast(rgb & 0xff);
    out[i + 3] = 255;
}

/// Draws the view of `cam` into `out` (w * h RGBA). `depth` has w items.
pub fn render(map: Map, textures: []const Texture, sprites: []const Sprite, cam: Camera, w: usize, h: usize, out: []u8, depth: []f64) void {
    for (0..h) |row| {
        const c = if (row < h / 2) cam.ceiling else cam.floor;
        for (0..w) |col| put(out, (row * w + col) * 4, c);
    }
    for (0..w) |col| {
        const r = rayDir(cam, col, w);
        const hit = cast(map, cam.x, cam.y, r[0], r[1]) orelse {
            depth[col] = std.math.inf(f64);
            continue;
        };
        depth[col] = hit.dist;
        const s = span(hit.dist, h);
        const top: usize = @intFromFloat(@max(0, @ceil(s.top - 0.5)));
        const bottom: usize = @intFromFloat(@min(@as(f64, @floatFromInt(h)), @ceil(s.top + s.len - 0.5)));
        const ti = hit.cell - 1;
        const dark = hit.face == .east or hit.face == .west;
        var row = top;
        while (row < bottom) : (row += 1) {
            var rgb: u32 = 0x808080;
            if (ti < textures.len and textures[ti].w > 0) {
                const t = textures[ti];
                const v = (@as(f64, @floatFromInt(row)) + 0.5 - s.top) / s.len;
                const tx: usize = @min(t.w - 1, @as(usize, @intFromFloat(hit.u * @as(f64, @floatFromInt(t.w)))));
                const ty: usize = @min(t.h - 1, @as(usize, @intFromFloat(@max(0, v) * @as(f64, @floatFromInt(t.h)))));
                const p = t.rgba[(ty * t.w + tx) * 4 ..][0..3];
                rgb = @as(u32, p[0]) << 16 | @as(u32, p[1]) << 8 | p[2];
            }
            if (dark) rgb = shade(rgb);
            put(out, (row * w + col) * 4, rgb);
        }
    }
    drawSprites(textures, sprites, cam, w, h, out, depth);
}

fn drawSprites(textures: []const Texture, sprites: []const Sprite, cam: Camera, w: usize, h: usize, out: []u8, depth: []const f64) void {
    // The order: far to near, by a sort of the indexes on a small array.
    var order: [64]usize = undefined;
    var dists: [64]f64 = undefined;
    const n = @min(sprites.len, order.len);
    const a = rad(cam.angle);
    const dx = @cos(a);
    const dy = @sin(a);
    const half = @tan(rad(cam.fov) / 2.0);
    for (0..n) |i| {
        order[i] = i;
        const sx = sprites[i].x - cam.x;
        const sy = sprites[i].y - cam.y;
        dists[i] = sx * dx + sy * dy;
    }
    std.mem.sort(usize, order[0..n], dists[0..n], struct {
        fn far(d: []f64, x: usize, y: usize) bool {
            return d[x] > d[y];
        }
    }.far);
    const fw: f64 = @floatFromInt(w);
    const fh: f64 = @floatFromInt(h);
    for (order[0..n]) |i| {
        const sp = sprites[i];
        if (sp.texture >= textures.len) continue;
        const t = textures[sp.texture];
        if (t.w == 0) continue;
        const relx = sp.x - cam.x;
        const rely = sp.y - cam.y;
        const z = relx * dx + rely * dy;
        if (z < 0.1) continue;
        // The side part, on the plane of the view.
        const side = (relx * -dy + rely * dx) / (half * z);
        const cx = (side + 1.0) / 2.0 * fw;
        const size = fh / z;
        const left = cx - size / 2.0;
        const top = (fh - size) / 2.0;
        var col: i64 = @intFromFloat(@max(0, @floor(left)));
        const right: i64 = @intFromFloat(@min(fw, @ceil(left + size)));
        while (col < right) : (col += 1) {
            const c: usize = @intCast(col);
            if (z >= depth[c]) continue;
            const u = (@as(f64, @floatFromInt(col)) + 0.5 - left) / size;
            if (u < 0 or u >= 1) continue;
            const tx: usize = @min(t.w - 1, @as(usize, @intFromFloat(u * @as(f64, @floatFromInt(t.w)))));
            var row: i64 = @intFromFloat(@max(0, @floor(top)));
            const bottom: i64 = @intFromFloat(@min(fh, @ceil(top + size)));
            while (row < bottom) : (row += 1) {
                const v = (@as(f64, @floatFromInt(row)) + 0.5 - top) / size;
                if (v < 0 or v >= 1) continue;
                const ty: usize = @min(t.h - 1, @as(usize, @intFromFloat(v * @as(f64, @floatFromInt(t.h)))));
                const p = t.rgba[(ty * t.w + tx) * 4 ..][0..4];
                if (p[3] == 0) continue;
                const o = (@as(usize, @intCast(row)) * w + c) * 4;
                @memcpy(out[o..][0..4], p);
            }
        }
    }
}

/// The wall under the pixel (px, py) of a view of w x h, or null for
/// the ceiling or the floor.
pub fn pick(map: Map, cam: Camera, w: usize, h: usize, px: usize, py: usize) ?Hit {
    if (px >= w or py >= h) return null;
    const r = rayDir(cam, px, w);
    const hit = cast(map, cam.x, cam.y, r[0], r[1]) orelse return null;
    const s = span(hit.dist, h);
    const y: f64 = @as(f64, @floatFromInt(py)) + 0.5;
    if (y < s.top or y >= s.top + s.len) return null;
    return hit;
}

fn four(p: [4]u8) [16]u8 {
    return p ++ p ++ p ++ p;
}

// A room of 5 x 5 with walls of texture 0 around, and one wall of
// texture 1 in the east wall at row 2.
const test_cells = [_]u8{
    1, 1, 1, 1, 1,
    1, 0, 0, 0, 1,
    1, 0, 0, 0, 2,
    1, 0, 0, 0, 1,
    1, 1, 1, 1, 1,
};
const test_map: Map = .{ .w = 5, .h = 5, .cells = &test_cells };

test "cast: the distance along the view and the face" {
    const hit = cast(test_map, 1.5, 2.5, 1, 0).?;
    try std.testing.expectEqual(@as(i64, 4), hit.x);
    try std.testing.expectEqual(@as(i64, 2), hit.y);
    try std.testing.expectEqual(Face.west, hit.face);
    try std.testing.expectApproxEqAbs(@as(f64, 2.5), hit.dist, 1e-9);
    try std.testing.expectEqual(@as(u8, 2), hit.cell);
    const up = cast(test_map, 1.5, 2.5, 0, -1).?;
    try std.testing.expectEqual(Face.south, up.face);
    try std.testing.expectApproxEqAbs(@as(f64, 1.5), up.dist, 1e-9);
    try std.testing.expectApproxEqAbs(@as(f64, 0.5), up.u, 1e-9);
}

test "render: the middle column has the wall of its texture, and no fish eye" {
    const red = four(.{ 200, 0, 0, 255 });
    const blue = four(.{ 0, 0, 200, 255 });
    const textures = [_]Texture{ .{ .w = 2, .h = 2, .rgba = &blue }, .{ .w = 2, .h = 2, .rgba = &red } };
    var out: [40 * 30 * 4]u8 = undefined;
    var depth: [40]f64 = undefined;
    render(test_map, &textures, &.{}, .{ .x = 1.5, .y = 2.5, .angle = 0, .ceiling = 0x000011, .floor = 0x001100 }, 40, 30, &out, &depth);
    // The middle row of the middle column: the red wall, darker (a west face).
    const mid = (15 * 40 + 20) * 4;
    try std.testing.expectEqual(@as(u8, 150), out[mid]);
    try std.testing.expectEqual(@as(u8, 0), out[mid + 2]);
    // The top row is the ceiling: the wall at 2.5 cells is 12 rows high.
    try std.testing.expectEqual(@as(u8, 0x11), out[(0 * 40 + 20) * 4 + 2]);
    // A flat wall: the depth of each column is the same.
    try std.testing.expectApproxEqAbs(depth[0], depth[39], 1e-9);
}

test "render: a sprite before the wall, and one behind it is hidden" {
    const wall = four(.{ 0, 0, 200, 255 });
    const coin = four(.{ 250, 250, 0, 255 });
    const textures = [_]Texture{ .{ .w = 2, .h = 2, .rgba = &wall }, .{ .w = 2, .h = 2, .rgba = &wall }, .{ .w = 2, .h = 2, .rgba = &coin } };
    var out: [40 * 30 * 4]u8 = undefined;
    var depth: [40]f64 = undefined;
    const sprites = [_]Sprite{ .{ .x = 3.0, .y = 2.5, .texture = 2 }, .{ .x = 6.0, .y = 2.5, .texture = 2 } };
    render(test_map, &textures, &sprites, .{ .x = 1.5, .y = 2.5, .angle = 0 }, 40, 30, &out, &depth);
    try std.testing.expectEqual(@as(u8, 250), out[(15 * 40 + 20) * 4]);
}

test "pick: the wall under a pixel, and none on the floor" {
    const cam: Camera = .{ .x = 1.5, .y = 2.5, .angle = 0 };
    const hit = pick(test_map, cam, 40, 30, 20, 15).?;
    try std.testing.expectEqual(@as(i64, 4), hit.x);
    try std.testing.expectEqual(@as(i64, 2), hit.y);
    try std.testing.expect(pick(test_map, cam, 40, 30, 20, 29) == null);
    // Turned to the south, the middle column meets the south wall.
    const down = pick(test_map, .{ .x = 1.5, .y = 2.5, .angle = 90 }, 40, 30, 20, 15).?;
    try std.testing.expectEqual(@as(i64, 4), down.y);
    try std.testing.expectEqual(Face.north, down.face);
}
