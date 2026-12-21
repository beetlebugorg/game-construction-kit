//! `gamekit::workarea`: the part of the main screen that a window may
//! use, as the list `X Y WIDTH HEIGHT` in points from the top left, or
//! an empty list when the system does not give it.
//!
//! On macOS the area is `visibleFrame` of the first `NSScreen`, the
//! screen with the menu bar: the frame less the menu bar and the Dock.
//! AppKit gives it from the bottom left with y up, so the top is the
//! height of the frame less the top of the area. ztk 1.0.0-beta.25 has
//! no size of the screen on macOS (`winfo screenwidth` gives 1920 by
//! 1080 there), so the window of gamekit sizes itself from this command.
//! The other systems give an empty list, and the window uses `winfo`.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const builtin = @import("builtin");
const ztcl = @import("ztcl");

const Interp = ztcl.Interp;
const Value = ztcl.Value;
const Error = ztcl.Error;
const Cmd = ztcl.interp.Cmd;

pub fn register(it: *Interp) !void {
    try it.register("gamekit::workarea", cmdWorkarea);
}

const Rect = extern struct { x: f64, y: f64, w: f64, h: f64 };

/// The area of the screen, top left origin, or null.
fn area() ?Rect {
    if (comptime builtin.os.tag != .macos) return null;
    return mac.area();
}

const mac = struct {
    const Id = *anyopaque;
    const Sel = *anyopaque;
    extern "c" fn objc_getClass(name: [*:0]const u8) ?Id;
    extern "c" fn sel_registerName(name: [*:0]const u8) Sel;
    extern "c" fn objc_msgSend() void;
    // A struct of 32 bytes comes back in memory on x86_64.
    extern "c" fn objc_msgSend_stret() void;

    fn rect(obj: Id, name: [*:0]const u8) Rect {
        if (comptime builtin.cpu.arch == .x86_64) {
            const f: *const fn (*Rect, Id, Sel) callconv(.c) void = @ptrCast(&objc_msgSend_stret);
            var r: Rect = undefined;
            f(&r, obj, sel_registerName(name));
            return r;
        }
        const f: *const fn (Id, Sel) callconv(.c) Rect = @ptrCast(&objc_msgSend);
        return f(obj, sel_registerName(name));
    }

    fn area() ?Rect {
        const cls = objc_getClass("NSScreen") orelse return null;
        const screens_f: *const fn (Id, Sel) callconv(.c) ?Id = @ptrCast(&objc_msgSend);
        const screens = screens_f(cls, sel_registerName("screens")) orelse return null;
        const count_f: *const fn (Id, Sel) callconv(.c) usize = @ptrCast(&objc_msgSend);
        if (count_f(screens, sel_registerName("count")) == 0) return null;
        const at_f: *const fn (Id, Sel, usize) callconv(.c) ?Id = @ptrCast(&objc_msgSend);
        const first = at_f(screens, sel_registerName("objectAtIndex:"), 0) orelse return null;
        const frame = rect(first, "frame");
        const vis = rect(first, "visibleFrame");
        if (vis.w < 1 or vis.h < 1) return null;
        return .{ .x = vis.x - frame.x, .y = frame.h - (vis.y - frame.y + vis.h), .w = vis.w, .h = vis.h };
    }
};

fn cmdWorkarea(it: *Interp, args: []const Value, _: ?*Cmd) Error!Value {
    if (args.len != 1) return it.fail("wrong # args: should be \"gamekit::workarea\"", .{});
    const r = area() orelse return .{ .str = "" };
    const text = try std.fmt.allocPrint(it.alloc(), "{d} {d} {d} {d}", .{
        @as(i64, @intFromFloat(@round(r.x))), @as(i64, @intFromFloat(@round(r.y))),
        @as(i64, @intFromFloat(@floor(r.w))),  @as(i64, @intFromFloat(@floor(r.h))),
    });
    return .{ .str = text };
}

test "no area off macOS" {
    if (builtin.os.tag != .macos) try std.testing.expect(area() == null);
}
