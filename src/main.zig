//! The `gamekit` program.
//!
//! `gamekit [flags] [project folder]` opens the window for the folder
//! (default: the current folder). The window script is the Tcl of
//! `src/ui/`, `src/sprite/`, `src/level/`, `src/sound/`, `src/game/`,
//! and `src/mcp/bridge.tcl`, joined in the order of `scripts.zig`.
//!
//! `gamekit --mcp [project folder]` is the MCP server for the agent
//! program. It runs `src/mcp/server.tcl` in an interpreter with no
//! window: the server reads JSON-RPC from stdin and sends each tool call
//! to the bridge of the window over a loopback socket.
//!
//! `gamekit --script FILE [args]` runs FILE in a headless app with the
//! commands of gamekit and the window scripts loaded, and exits with the
//! status of `exit`. The tests and the `./dev` tool use this mode.
//!
//! Each mode gets the commands of the models (`api.zig`) and the
//! capabilities of `host.zig`.
//!
//! Copyright (c) 2026 Jeremy Collins
//! SPDX-License-Identifier: GPL-3.0-or-later

const std = @import("std");
const Io = std.Io;
const ztcl = @import("ztcl");
const ztk = @import("ztk");
const host = @import("host.zig");
const api = @import("api.zig");
const scripts = @import("scripts.zig");

const usage =
    \\usage: gamekit [flags] [project folder]
    \\       gamekit --mcp [project folder]
    \\       gamekit --script FILE [args]
    \\  --agent PROGRAM       the agent program behind Bit (default: claude from the PATH; - for none)
    \\  --headless            use the headless backend
    \\  --dark                the dark color scheme
    \\  --demo NAME           the demo project of an empty folder: c64 (the default), nes, maze, or none
    \\  --eval SCRIPT         run SCRIPT after the window is built
    \\  --fetch-speech MODEL  download a speech model of ztcl::speech, with progress lines (the window runs it)
    \\  --mcp                 serve the MCP tools of the project on stdin and stdout
    \\  --script FILE         run FILE headless with the commands of gamekit, then exit
    \\  --version             print the version
    \\
;

pub const version = "0.1.0";

const debug = @import("builtin").mode == .debug;

fn write(ctx: ?*anyopaque, bytes: []const u8) void {
    const w: *Io.Writer = @ptrCast(@alignCast(ctx.?));
    w.writeAll(bytes) catch {};
    w.flush() catch {};
}

var exit_out: ?*Io.Writer = null;
var exit_err: ?*Io.Writer = null;

fn exitNow(code: u8) noreturn {
    if (exit_out) |o| o.flush() catch {};
    if (exit_err) |e| e.flush() catch {};
    std.process.exit(code);
}

fn fail(err: *Io.Writer, comptime fmt: []const u8, args: anytype) noreturn {
    err.print(fmt, args) catch {};
    err.flush() catch {};
    std.process.exit(1);
}

pub fn main(init: std.process.Init) !void {
    const start_us = ztk.loop.system_clock.now(null);
    const arena = init.arena.allocator();
    const io = init.io;
    // The allocator of a Debug build keeps no stack of an allocation: the
    // stack of each one took most of the time of the window, in the
    // unwinder of DWARF. GAMEKIT_LEAK_FRAMES=N keeps N frames, so a leak
    // at the exit names its caller.
    const frames: usize = if (init.environ_map.get("GAMEKIT_LEAK_FRAMES")) |v| std.fmt.parseInt(usize, v, 10) catch 0 else 0;
    var safe: std.heap.SafeAllocator = .init(std.heap.page_allocator, .{ .stack_trace_frames = frames });
    defer if (debug) {
        _ = safe.deinit();
    };
    const gpa = if (debug) safe.allocator() else init.gpa;
    const args = try init.minimal.args.toSlice(arena);
    var err_buf: [1024]u8 = undefined;
    var err_w: Io.File.Writer = .initStreaming(.stderr(), io, &err_buf);
    const err = &err_w.interface;
    var out_buf: [4096]u8 = undefined;
    var out_w: Io.File.Writer = .initStreaming(.stdout(), io, &out_buf);
    const out = &out_w.interface;
    exit_out = out;
    exit_err = err;
    defer out.flush() catch {};
    defer err.flush() catch {};

    var headless = false;
    var dark = false;
    var mcp = false;
    var fetch_model: ?[]const u8 = null;
    var agent: ?[]const u8 = null;
    var eval_text: []const u8 = "";
    var demo: []const u8 = "c64";
    var script_file: ?[]const u8 = null;
    var script_args: []const []const u8 = &.{};
    var project: ?[]const u8 = null;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const a: []const u8 = args[i];
        const has_value = i + 1 < args.len;
        if (std.mem.eql(u8, a, "--headless")) {
            headless = true;
        } else if (std.mem.eql(u8, a, "--dark")) {
            dark = true;
        } else if (std.mem.eql(u8, a, "--mcp")) {
            mcp = true;
        } else if (std.mem.eql(u8, a, "--fetch-speech") and has_value) {
            i += 1;
            fetch_model = args[i];
        } else if (std.mem.eql(u8, a, "--agent") and has_value) {
            i += 1;
            agent = args[i];
        } else if (std.mem.eql(u8, a, "--demo") and has_value) {
            i += 1;
            demo = args[i];
            if (!std.mem.eql(u8, demo, "c64") and !std.mem.eql(u8, demo, "nes") and !std.mem.eql(u8, demo, "maze") and !std.mem.eql(u8, demo, "none"))
                fail(err, "gamekit: --demo must be c64, nes, maze, or none\n", .{});
        } else if (std.mem.eql(u8, a, "--eval") and has_value) {
            i += 1;
            eval_text = args[i];
        } else if (std.mem.eql(u8, a, "--script") and has_value) {
            script_file = args[i + 1];
            const rest = args[i + 2 ..];
            const list = try arena.alloc([]const u8, rest.len);
            for (rest, 0..) |r, k| list[k] = r;
            script_args = list;
            break;
        } else if (std.mem.eql(u8, a, "--version") or std.mem.eql(u8, a, "version")) {
            try out.print("gamekit {s}\n", .{version});
            return;
        } else if (std.mem.eql(u8, a, "--help") or std.mem.eql(u8, a, "-h")) {
            try out.writeAll(usage);
            return;
        } else if (a.len > 0 and a[0] == '-') {
            fail(err, "gamekit: unknown flag {s}\n{s}", .{ a, usage });
        } else project = a;
    }

    // The folder of the process, not $PWD: a parent that changes the
    // folder of a child (the run step of zig build, `exec` after `cd`
    // in ztcl) keeps its own PWD, and a script path or a project folder
    // then resolved in the folder of the parent.
    const cwd = try std.process.currentPathAlloc(io, arena);
    const folder = if (project) |p| try std.fs.path.resolve(arena, &.{ cwd, p }) else cwd;

    var it: ztcl.Interp = undefined;
    try it.init(gpa);
    defer it.deinit();
    try it.setTclVersion(ztcl.interp.TclVersion.parse("9.1").?);
    it.output = .{ .ctx = if (mcp) err else out, .write = write, .err = write, .err_ctx = err };
    try host.setup(&it, arena, io, init.environ_map, gpa);
    try api.register(&it);
    try @import("game/api.zig").register(&it, gpa);
    defer @import("game/api.zig").deinit();
    try @import("level/api.zig").register(&it);
    try @import("ui/screen.zig").register(&it);
    _ = try it.eval("namespace eval ::gk {}");
    try it.setVar("::gk::project", .{ .str = folder });
    try it.setVar("::gk::version", .{ .str = version });
    // The system, which tcl_platform of ztcl does not give.
    try it.setVar("::gk::os", .{ .str = @tagName(@import("builtin").os.tag) });
    try it.setVar("::gk::optimize", .{ .str = @tagName(@import("builtin").mode) });
    try it.setVar("::gk::exe", .{ .str = std.process.executablePathAlloc(io, arena) catch "" });

    if (fetch_model) |m| {
        // The only network of gamekit: the files of a speech model, from
        // Hugging Face, in a process of its own.
        if (comptime @hasField(ztcl.Interp, "hosts")) {
            it.hosts.net = (try ztcl.sock.parsePolicy(arena, "allow=huggingface.co:443,*.hf.co:443")).?;
        }
        try ztcl.chan.useStdio(&it);
        try it.setVar("::gk::model", .{ .str = m });
        _ = it.eval(scripts.fetch_speech) catch {
            const info = it.str(it.getVarPlain("::errorInfo") catch it.result) catch "error";
            fail(err, "gamekit --fetch-speech: {s}\n", .{info});
        };
        return;
    }

    if (mcp) {
        // The MCP server has no window: stdin, stdout, and a socket.
        try ztcl.chan.useStdio(&it);
        _ = it.eval(scripts.mcp_server) catch {
            const info = it.str(it.getVarPlain("::errorInfo") catch it.result) catch "error";
            fail(err, "gamekit --mcp: {s}\n", .{info});
        };
        return;
    }

    const path_env = init.environ_map.get("PATH") orelse "/usr/bin:/bin";
    const search = try host.agentSearchPath(arena, path_env, init.environ_map.get("HOME") orelse "");
    try it.setVar("::gk::agent_searched", .{ .str = search });
    // A script (the tests) talks to no agent unless --agent names one.
    const found = if (script_file != null) null else host.findProgram(arena, io, search, "claude") catch null;
    var agent_prog = agent orelse found orelse "";
    if (std.mem.eql(u8, agent_prog, "-")) agent_prog = "";
    try it.setVar("::gk::agent", .{ .str = agent_prog });
    try it.setVar("::gk::dark", .{ .str = if (dark) "1" else "0" });
    try it.setVar("::gk::headless", .{ .str = if (headless or script_file != null) "1" else "0" });

    var env: ztk.backend.Env = .fromMap(init.environ_map);
    if (headless or script_file != null) env.headless = true;
    // The real clock in each mode: a test waits on the sockets of the
    // bridge with a timeout of `after`, which the virtual clock fires at
    // once.
    const be = ztk.backend.open(gpa, env, true) catch |e|
        fail(err, "gamekit: no window backend ({s}). Use --headless.\n", .{@errorName(e)});
    defer be.deinit();

    const app = try ztk.App.init(gpa, &it, .{
        .platform = be.platform(),
        .dark = dark,
        .io = io,
        .root_class = "Gamekit",
        .app_name = "gamekit",
        .on_exit = exitNow,
        .render_mode = .threaded,
        .start_us = start_us,
    });
    defer app.deinit();
    // Interp.deinit runs no delete callback of a command, so the speech
    // model needs its own close.
    defer _ = it.eval("::gk::voice::stt::speech::unload") catch {};

    var main_script: []const u8 = undefined;
    if (script_file) |f| {
        // A script has stdin and stdout, as in tclsh (the fake agent of
        // the tests reads its requests on stdin).
        try ztcl.chan.useStdio(&it);
        const file = try std.fs.path.resolve(arena, &.{ cwd, f });
        var argv: std.ArrayList(u8) = .empty;
        for (script_args) |sa| {
            try argv.appendSlice(arena, " {");
            try argv.appendSlice(arena, sa);
            try argv.append(arena, '}');
        }
        main_script = try std.fmt.allocPrint(arena, "{s}\nset ::argv [list{s}]\nset ::argc [llength $::argv]\nset ::argv0 {{{s}}}\nsource {{{s}}}\n", .{ scripts.all, argv.items, file, file });
    } else {
        const demo_word = if (std.mem.eql(u8, demo, "none")) "{}" else demo;
        main_script = try std.fmt.allocPrint(arena, "{s}\ngk::app::start {s}\n{s}\n", .{ scripts.all, demo_word, eval_text });
    }
    var status: u8 = 0;
    if (app.runScript(main_script)) |_| {
        app.run() catch |e| {
            err.print("{s}\n", .{if (e == error.TclError) it.str(it.result) catch "error" else @errorName(e)}) catch {};
            status = 1;
        };
    } else |e| {
        const info = if (e == error.TclError) it.str(it.getVarPlain("::errorInfo") catch it.result) catch "error" else @errorName(e);
        err.print("{s}\n", .{info}) catch {};
        status = 1;
    }
    out.flush() catch {};
    err.flush() catch {};
    if (status != 0) exitNow(status);
}

test {
    _ = @import("api.zig");
    _ = @import("game/machine.zig");
    _ = @import("level/api.zig");
    _ = @import("ui/screen.zig");
    _ = @import("game/fake.zig");
    _ = @import("game/audio.zig");
    _ = @import("target/c64/machine.zig");
}
