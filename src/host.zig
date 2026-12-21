//! The host side of gamekit: the capabilities of the interpreter, the
//! clocks, the sound output, and the search for the agent program.
//!
//! gamekit is a desktop tool, as wish is, so the file commands use the
//! real paths of the host (`fsroot.setHost`). The interpreter has `exec`
//! for the terminal pane and for the player of a WAV file, `socket` with
//! the loopback policy for the MCP bridge, the event loop, and the
//! clock. The terminal pane runs a program with the full power of the
//! user, and `exec` is not a sandbox.
//!
//! On macOS the CoreAudio output of ztcl gives `ztcl::audio play`, and on
//! Linux the ALSA output does, as in the `ztk` program.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const Io = std.Io;
const builtin = @import("builtin");
const ztcl = @import("ztcl");
const ztk = @import("ztk");

var host_io: Io = undefined;

fn hostNow(_: ?*anyopaque) i64 {
    const t = Io.Clock.real.now(host_io);
    return @intCast(@divFloor(t.toNanoseconds(), 1000));
}

fn hostTicks(_: ?*anyopaque) i64 {
    const t = Io.Clock.awake.now(host_io);
    return @intCast(@divFloor(t.toNanoseconds(), 1000));
}

fn hostSleep(_: ?*anyopaque, micros: i64) void {
    Io.sleep(host_io, .fromNanoseconds(micros * 1000), .awake) catch {};
}

fn hostZone(_: ?*anyopaque, name: []const u8, a: std.mem.Allocator) ?[]const u8 {
    return ztk.timezone.named(host_io, name, a);
}

fn hostLocal(_: ?*anyopaque, a: std.mem.Allocator) ?[]const u8 {
    return ztk.timezone.system(host_io, a);
}

var coreaudio_out: ztcl.coreaudio.HostOutput = undefined;
var alsa_out: if (@hasDecl(ztcl, "alsa")) ztcl.alsa.HostOutput else void = undefined;

/// The capabilities of the window and of the MCP server.
pub const caps = [_][]const u8{ "file", "channels", "exec", "socket", "event", "clock", "env", "package", "audio", "mic" };

pub fn setup(it: *ztcl.Interp, arena: std.mem.Allocator, io: Io, environ: *const std.process.Environ.Map, gpa: std.mem.Allocator) !void {
    host_io = io;
    // ztcl 1.0.0-beta.25 keeps the hosts in `it.hosts`; beta.13 kept
    // them in fields of their own.
    if (comptime @hasField(ztcl.Interp, "hosts")) {
        it.hosts.clock = .{ .now = hostNow, .zone = hostZone, .local = hostLocal };
        it.hosts.event = .{ .now = hostTicks, .sleep = hostSleep };
    } else {
        it.clock_host = .{ .now = hostNow, .zone = hostZone, .local = hostLocal };
        it.event_host = .{ .now = hostTicks, .sleep = hostSleep };
    }
    var table: ztcl.device.Host = .{};
    var sound = false;
    if (comptime ztcl.coreaudio.supported) {
        coreaudio_out = .{ .gpa = gpa };
        coreaudio_out.fill(&table);
        sound = true;
    } else if (comptime @hasDecl(ztcl, "alsa") and ztcl.alsa.supported) {
        alsa_out = .{ .gpa = gpa };
        alsa_out.fill(&table);
        sound = true;
    }
    if (sound) {
        if (comptime @hasField(ztcl.Interp, "hosts")) it.hosts.device = table else it.device_host = table;
    }
    var bits: @typeInfo(@TypeOf(ztcl.Interp.allow)).@"fn".param_types[1].? = 0;
    for (caps) |c| bits |= @backingInt(std.meta.stringToEnum(ztcl.interp.Capability, c).?);
    try it.allow(bits);
    // The environment of each program of `exec` and of the terminal pane.
    var list: std.ArrayList([:0]const u8) = .empty;
    var iter = environ.iterator();
    while (iter.next()) |e| {
        try list.append(arena, try std.fmt.allocPrintSentinel(arena, "{s}={s}", .{ e.key_ptr.*, e.value_ptr.* }, 0));
        const name = try std.fmt.allocPrint(arena, "env({s})", .{e.key_ptr.*});
        it.setVar(name, .{ .str = e.value_ptr.* }) catch {};
    }
    if (comptime @hasField(ztcl.Interp, "hosts")) it.hosts.exec.env = list.items else it.exec_host.env = list.items;
    try ztcl.fsroot.setHost(it);
}

/// The search path of the agent program: the PATH of the launch, then
/// the folders where the installers put `claude`. A launch from Finder
/// or the Dock on macOS has only /usr/bin and /bin in its PATH.
pub fn agentSearchPath(arena: std.mem.Allocator, path: []const u8, home: []const u8) ![]const u8 {
    const user = if (home.len > 0)
        try std.fmt.allocPrint(arena, "{s}/.local/bin:{s}/.claude/local", .{ home, home })
    else
        "";
    return std.fmt.allocPrint(arena, "{s}:{s}:/opt/homebrew/bin:/usr/local/bin", .{ path, user });
}

test "agent search path adds the install folders after the PATH of the launch" {
    const alloc = std.testing.allocator;
    const got = try agentSearchPath(alloc, "/usr/bin:/bin", "/home/kid");
    defer alloc.free(got);
    try std.testing.expectEqualStrings("/usr/bin:/bin:/home/kid/.local/bin:/home/kid/.claude/local:/opt/homebrew/bin:/usr/local/bin", got);
    const none = try agentSearchPath(alloc, "/usr/bin:/bin", "");
    defer alloc.free(none);
    try std.testing.expectEqualStrings("/usr/bin:/bin::/opt/homebrew/bin:/usr/local/bin", none);
}

/// The full path of `name` in the folders of `path`, or null.
pub fn findProgram(arena: std.mem.Allocator, io: Io, path: []const u8, name: []const u8) !?[]const u8 {
    const sep: u8 = if (builtin.os.tag == .windows) ';' else ':';
    var dirs = std.mem.tokenizeScalar(u8, path, sep);
    while (dirs.next()) |dir| {
        if (dir.len == 0 or dir[0] != '/') continue;
        const full = try std.fs.path.join(arena, &.{ dir, name });
        const st = Io.Dir.cwd().statFile(io, full, .{}) catch continue;
        if (st.kind == .file) return full;
    }
    return null;
}
